// Medidor de fluidez para `.github/workflows/profile.yml`. Se inyecta en la app del simulador (DYLD_INSERT_LIBRARIES) y, sin que
// ella lo note, apunta en el archivo METER_OUT, con la hora de cada cosa:
//
//   A <hora> <proceso>                                      la app arranca
//   T <hora> B|E <x> <y>                                    un dedo toca la pantalla (B) o la deja (E)
//   P <hora> <ms> <ms de procesador> <ms dibujando>         una pasada del hilo principal, de despertarse a volver a dormirse
//   D <hora> <ms> <ancho> <alto> <x> <y> <capa> <dueño>     una capa que se dibuja de nuevo, y dónde está su centro
//   H <hora> <vista> <qué>                                  una pantalla entera se entera de un cambio (el tinte, un rasgo de iOS):
//                                                           todo lo que hay en ella se vuelve a dibujar
//
// Mientras dura una pasada no puede salir ningún fotograma nuevo que dependa de la app: a 120 Hz, lo que pasa de 8,3 ms se ve.
// `tools/meter_report.py` lo resume toque a toque. Nunca va dentro de una app: solo existe mientras se mide.
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <time.h>

static FILE *out;
/// Lo que la pasada de ahora lleva dibujando.
static double drawing;
static __thread int depth;

static double wall(void) { return CFAbsoluteTimeGetCurrent() + kCFAbsoluteTimeIntervalSince1970; }

static double processor(void) {
    struct timespec t;
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t);
    return (double)t.tv_sec + (double)t.tv_nsec / 1e9;
}

#pragma mark - Pasadas del hilo principal

static void watchPasses(void) {
    static double began, spent;
    CFRunLoopObserverRef first = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopEntry | kCFRunLoopAfterWaiting, true, LONG_MIN, ^(CFRunLoopObserverRef observer, CFRunLoopActivity activity) {
        if (began > 0) return;
        began = CACurrentMediaTime();
        spent = processor();
        drawing = 0;
    });
    // El último de todos: después de que Core Animation haya mandado los cambios.
    CFRunLoopObserverRef last = CFRunLoopObserverCreateWithHandler(NULL, kCFRunLoopBeforeWaiting | kCFRunLoopExit, true, LONG_MAX, ^(CFRunLoopObserverRef observer, CFRunLoopActivity activity) {
        if (began == 0) return;
        double length = CACurrentMediaTime() - began;
        if (length > 0.0005) {
            fprintf(out, "P %.4f %.2f %.2f %.2f\n", wall() - length, length * 1000, (processor() - spent) * 1000, drawing * 1000);
        }
        began = 0;
    });
    CFRunLoopAddObserver(CFRunLoopGetMain(), first, kCFRunLoopCommonModes);
    CFRunLoopAddObserver(CFRunLoopGetMain(), last, kCFRunLoopCommonModes);
}

#pragma mark - Dedos

static void watchTouches(void) {
    Method method = class_getInstanceMethod([UIApplication class], @selector(sendEvent:));
    void (*original)(id, SEL, UIEvent *) = (void (*)(id, SEL, UIEvent *))method_getImplementation(method);
    method_setImplementation(method, imp_implementationWithBlock(^(UIApplication *application, UIEvent *event) {
        if (event.type == UIEventTypeTouches) {
            for (UITouch *touch in event.allTouches) {
                if (touch.phase != UITouchPhaseBegan && touch.phase != UITouchPhaseEnded) continue;
                CGPoint place = [touch locationInView:nil];
                fprintf(out, "T %.4f %c %.0f %.0f\n", wall(), touch.phase == UITouchPhaseBegan ? 'B' : 'E', place.x, place.y);
            }
        }
        original(application, @selector(sendEvent:), event);
    }));
}

#pragma mark - Capas que se dibujan

static void note(CALayer *layer, double spent) {
    CGRect bounds = layer.bounds;
    CGPoint middle = [layer convertPoint:CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)) toLayer:nil];
    id owner = layer.delegate;
    fprintf(out, "D %.4f %.3f %.0f %.0f %.0f %.0f %s %s\n", wall(), spent * 1000, bounds.size.width, bounds.size.height, middle.x, middle.y,
            class_getName(object_getClass(layer)), owner ? class_getName(object_getClass(owner)) : "-");
    if (NSThread.isMainThread) drawing += spent;
}

static BOOL isLayer(Class type) {
    for (Class each = type; each; each = class_getSuperclass(each)) if (each == [CALayer class]) return YES;
    return NO;
}

/// Todas las clases de capa que se dibujan a su manera, y cada una una sola vez.
static void watchDrawing(void) {
    static NSMutableSet<NSString *> *known;
    if (!known) known = [NSMutableSet set];
    SEL display = @selector(display);
    unsigned int count = 0;
    Class *types = objc_copyClassList(&count);
    for (unsigned int i = 0; i < count; i++) {
        Class type = types[i];
        if (!isLayer(type)) continue;
        NSString *name = @(class_getName(type));
        if ([known containsObject:name]) continue;
        [known addObject:name];
        unsigned int own = 0;
        Method *methods = class_copyMethodList(type, &own);
        for (unsigned int j = 0; j < own; j++) {
            if (method_getName(methods[j]) != display) continue;
            void (*original)(id, SEL) = (void (*)(id, SEL))method_getImplementation(methods[j]);
            method_setImplementation(methods[j], imp_implementationWithBlock(^(CALayer *layer) {
                // Una clase que llama a la de arriba es la misma capa dibujándose una vez.
                if (depth > 0) return original(layer, display);
                depth++;
                double start = CACurrentMediaTime();
                original(layer, display);
                depth--;
                note(layer, CACurrentMediaTime() - start);
            }));
        }
        free(methods);
    }
    free(types);
}

#pragma mark - Cambios que llegan a una pantalla entera

/// La vista que lleva dentro una pantalla de SwiftUI.
static BOOL isScreen(UIView *view) { return strstr(class_getName(object_getClass(view)), "HostingView") != NULL; }

static void tell(UIView *view, NSString *what) {
    if (what.length == 0) return;
    NSString *line = [[what stringByReplacingOccurrencesOfString:@" " withString:@""] stringByReplacingOccurrencesOfString:@"\n" withString:@""];
    fprintf(out, "H %.4f %p %.1800s\n", wall(), view, line.UTF8String);
}

/// Lo que está en marcha, de dentro afuera: quién ha pedido el cambio.
static NSString *callers(void) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *frame in NSThread.callStackSymbols) {
        // «4   UIKitCore   0x0000000185e0 -[UIView loQueSea] + 120»
        NSRange start = [frame rangeOfString:@" 0x"], end = [frame rangeOfString:@" + " options:NSBackwardsSearch];
        if (start.location == NSNotFound || end.location == NSNotFound || end.location < NSMaxRange(start)) continue;
        NSString *rest = [frame substringWithRange:NSMakeRange(NSMaxRange(start), end.location - NSMaxRange(start))];
        NSRange space = [rest rangeOfString:@" "];
        if (space.location == NSNotFound) continue;
        NSString *name = [rest substringFromIndex:NSMaxRange(space)];
        // Lo de siempre al final de la pila, y lo del propio medidor, no dicen nada.
        if ([name hasPrefix:@"__"] || [name containsString:@"block_invoke"] || [name isEqualToString:@"callers"]) continue;
        [names addObject:name.length > 90 ? [name substringToIndex:90] : name];
        if (names.count == 26) break;
    }
    return [names componentsJoinedByString:@"<"];
}

/// Los rasgos que no eran así antes. Los de dentro de iOS no salen en la descripción: esos, por su nombre.
static NSString *difference(UITraitCollection *before, UITraitCollection *after) {
    NSArray<NSString *> *(^list)(UITraitCollection *) = ^(UITraitCollection *traits) {
        NSString *text = traits.description ?: @"";
        NSRange head = [text rangeOfString:@"; "];
        return [(head.location == NSNotFound ? text : [text substringFromIndex:NSMaxRange(head)]) componentsSeparatedByString:@", "];
    };
    NSSet *known = [NSSet setWithArray:list(before)];
    NSMutableArray *fresh = [NSMutableArray array];
    for (NSString *trait in list(after)) if (![known containsObject:trait]) [fresh addObject:trait];
    if (fresh.count == 0) {
        for (Class trait in (id<NSFastEnumeration>)[after changedTraitsFromTraitCollection:before]) [fresh addObject:NSStringFromClass(trait)];
        [fresh addObject:callers()];
    }
    return [fresh componentsJoinedByString:@","];
}

static void watchScreens(void) {
    // Nombres de dentro de UIKit: si algún día cambian, esto deja de apuntarse y ya está.
    SEL traits = NSSelectorFromString(@"_traitCollectionDidChangeInternal:");
    Method method = class_getInstanceMethod(UIView.class, traits);
    if (method) {
        // Lo que recibe no tiene por qué ser un objeto: ni se mira. Los rasgos de antes se guardan aquí.
        static const char last;
        void (*original)(id, SEL, const void *) = (void (*)(id, SEL, const void *))method_getImplementation(method);
        method_setImplementation(method, imp_implementationWithBlock(^(UIView *view, const void *change) {
            if (isScreen(view)) {
                UITraitCollection *before = objc_getAssociatedObject(view, &last), *now = view.traitCollection;
                tell(view, before ? [@"rasgos:" stringByAppendingString:difference(before, now)] : @"rasgos:los-primeros");
                objc_setAssociatedObject(view, &last, now, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            original(view, traits, change);
        }));
    }
    SEL tint = NSSelectorFromString(@"_tintColorDidChange");
    method = class_getInstanceMethod(UIView.class, tint);
    if (method) {
        void (*original)(id, SEL) = (void (*)(id, SEL))method_getImplementation(method);
        method_setImplementation(method, imp_implementationWithBlock(^(UIView *view) {
            if (isScreen(view)) tell(view, [NSString stringWithFormat:@"tinte:%ld", (long)view.tintAdjustmentMode]);
            original(view, tint);
        }));
    }
    method = class_getInstanceMethod(UIView.class, @selector(setTintAdjustmentMode:));
    void (*original)(id, SEL, UIViewTintAdjustmentMode) = (void (*)(id, SEL, UIViewTintAdjustmentMode))method_getImplementation(method);
    method_setImplementation(method, imp_implementationWithBlock(^(UIView *view, UIViewTintAdjustmentMode mode) {
        tell(view, [NSString stringWithFormat:@"modo-del-tinte:%ld,%s", (long)mode, class_getName(object_getClass(view))]);
        original(view, @selector(setTintAdjustmentMode:), mode);
    }));
}

#pragma mark - Al arrancar

__attribute__((constructor)) static void start(void) {
    const char *path = getenv("METER_OUT");
    if (!path || !(out = fopen(path, "a"))) return;
    setvbuf(out, NULL, _IOFBF, 1 << 18);
    fprintf(out, "A %.4f %d\n", wall(), getpid());
    watchPasses();
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil queue:nil
                                                usingBlock:^(NSNotification *notification) {
        watchTouches();
        watchScreens();
        watchDrawing();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ watchDrawing(); });
    }];
    // Lo apuntado va al disco una vez por segundo, desde otro hilo.
    static dispatch_source_t timer;
    timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), NSEC_PER_SEC, NSEC_PER_SEC / 10);
    dispatch_source_set_event_handler(timer, ^{ fflush(out); });
    dispatch_resume(timer);
}
