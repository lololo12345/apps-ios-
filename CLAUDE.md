# Instrucciones para Claude

## Antes de crear una app nueva
0. Ofrece siempre 5 ideas de apps distintas, cada una en una o dos líneas, para que el usuario elija.
1. Cuando elija una, presenta la propuesta de forma breve: problema que resuelve y para quién, funcionalidades,
   pantallas, tecnologías y qué queda fuera del alcance.
2. Espera a que el usuario la acepte explícitamente. Si pide cambios, ajusta la propuesta y vuelve a presentarla.
3. Solo después de la aceptación, empieza a desarrollar.

## Mejorar una app ya hecha
- Antes de añadir juegos, pantallas o funciones nuevas a una app existente, presenta las ideas (qué es y cómo
  funciona cada una, en pocas líneas) y espera a que el usuario diga cuáles quiere. Solo entonces desarróllalas.
  Pulir, arreglar fallos, optimizar o añadir contenido a lo que ya existe no necesita esa aprobación.

## Plataformas
- Cuando el usuario pida una app nueva, pregúntale SIEMPRE para qué plataforma la quiere: iPhone, Android o las dos.
  Hazlo antes de presentar la propuesta, y que la propuesta refleje la elección.
- iPhone: SwiftUI, carpeta `<App>/` creada con `tools/new_ios_app.py` (ver el flujo abajo). Se entrega el `.ipa`.
- Android: Kotlin + Jetpack Compose, carpeta `<App>Android/` creada con `tools/new_android_app.py` (ver el flujo
  abajo). Se entrega el `.apk`.
- Si más adelante pide la otra plataforma de una app ya hecha, pórtala con las mismas funciones y contenido.

## Repositorio
- Todo el trabajo de apps (iPhone y Android) va en este repositorio (`lololo12345/apps-ios-`).
- No uses el repositorio `Historias-Tiktok`: es para otra cosa.

## Cómo construir una app de iPhone (flujo)
1. `python3 tools/new_ios_app.py <Nombre> <bundle.id> --display "…" --summary "…" --accent HEX --background HEX [--kit] [--widget] [--dark]`
   crea la app completa, compilable y con tests (diseño base, icono provisional, ajustes con selector de
   apariencia Automático/Claro/Oscuro, utilidades de UI tests, README) y la añade al índice. La CI la detecta sola.
   `--dark` solo elige el modo con el que empieza; el usuario siempre puede cambiarlo en Ajustes → Apariencia.
   Las plantillas son archivos Swift reales en `tools/templates/ios/` (marcadores `__clave__`): mejóralas ahí.
2. La lógica va en `<App>Kit/` (solo Foundation). `tools/check_swift.sh <App>` comprueba en segundos la sintaxis de
   TODOS los archivos Swift de la app (pantallas, tests, widget) y compila el Kit: úsalo antes de cada push.
   Para probar contenido y generadores a fondo: `tools/check_swift.sh --run <App> script.swift`.
   `tools/check_types.sh <App>` comprueba además los TIPOS de las pantallas y los tests, y los errores de concurrencia de Swift 6, en unos
   25 segundos (con copias de las firmas de Apple en `tools/apple-stubs/`): pásalo también antes de cada push. Si dice «cannot find X» de algo que existe en iOS,
   añade su firma ahí.
   `tools/run_logic_tests.sh <App>` pasa aquí, en menos de un minuto, las pruebas que no necesitan un iPhone (reglas, mazos, contenido, lo que se guarda),
   cada suite por su lado: no esperes un cuarto de hora a que la CI diga que una carta está repetida. Como el anterior, solo con las apps cuyas librerías
   de Apple estén en `tools/apple-stubs/` (Ronda y las recién creadas).
3. Push a `main`: la CI solo compila y prueba las apps que han cambiado (`tools/ci_plan.py`). Si cambian `tools/`
   (generador, plantillas), genera y prueba solo «Plantilla»; si cambia `ios.yml`, prueba todas las apps.
4. Revisa SIEMPRE las capturas antes de entregar: `python3 -I tools/contact_sheet.py <carpeta> hoja.jpg`.
   Avisa solo de capturas casi vacías (a mitad de animación) o repetidas (un toque que no hizo nada); además, míralas:
   textos cortados, solapes, contraste, datos vacíos. Si algo se ve mal, se arregla antes de entregar.
   Las transiciones no se ven en una captura: cambia `.github/film-request` (primera línea, la app) y `film.yml` graba en vídeo
   cada recorrido de `<App>UITests/FilmTests.swift` (una línea `solo: testA testB` graba solo esos). Descarga el artefacto `film`
   y saca los fotogramas con `ffmpeg` (`-ss` antes de `-i` cae en otro sitio: usa el filtro `select`).
   Para saber en qué gasta el tiempo cada cambio de pantalla: `.github/profile-request` y `profile.yml` (`sample`, en Release:
   Instruments no consigue engancharse en la CI; escenas en `<App>UITests/ProfileTests.swift`, que avisan con `measure()` de cuándo
   empezar; artefacto `perfil`); `tools/profile_report.py <App> <carpeta>` lo resume. Con una línea «medidor: testA» dice además cuándo se para
   el hilo principal y qué se redibuja de más. Cómo se leen la película y el medidor, y todo lo que han enseñado: `docs/swiftui-fluido.md`.
   Compara SIEMPRE las capturas nuevas con las de una versión anterior, por parejas: así se ve lo que se ha perdido por el camino
   (un borde, un número), que en una hoja suelta no llama la atención.
5. Entrega el `.ipa` solo de un commit con la CI en verde, y comprueba que el widget va dentro (`Payload/<App>.app/PlugIns`).
6. Actualiza el README de la app con las mejores capturas (`<App>/docs/screenshots/`).
7. La documentación se sube junto con código de la app: un push que solo la toca sustituye a la prueba que estuviera en cola y no
   prueba nada.

## Cómo construir una app de Android (flujo)
1. `python3 tools/new_android_app.py <Nombre> <application.id> --display "…" --summary "…" --accent HEX --background HEX`
   crea `<Nombre>Android/` completa: Gradle con las mismas versiones que RondaAndroid (`tools/android/`), clave de
   firma propia, tema oscuro con tarjetas de cristal, navegación inferior, ajustes guardados, tests de lógica y de
   interfaz con capturas (Robolectric + Roborazzi) y README.
2. Aquí se puede compilar y probar todo: `cd <Nombre>Android && ./gradlew testDebugUnitTest assembleRelease --offline`
   (SDK en `/root/android-sdk`). Capturas en `app/build/screenshots`; revísalas con `tools/contact_sheet.py`.
3. La CI (`android.yml`) solo prueba las apps Android que han cambiado y, si cambia el generador, crea y prueba
   «PlantillaAndroid».
4. Si es el port de una app de iPhone: mismas funciones y contenido; la lógica del `<App>Kit` se traduce a `core/`.

## Lista de calidad (lo aprendido en Relato, Ronda, Plan B, Isla, Chispa y Mochila)
**Diseño y fluidez**
- Antes de hacer o cambiar pantallas o animaciones de una app de iPhone, lee `docs/swiftui-fluido.md`: qué se repinta sin que nadie lo pida, cómo
  se mueve y se cambia cada cosa, y el componente de Ronda que ya lo resuelve.
- iOS 26 con Liquid Glass (`glassEffect`, `.buttonStyle(.glass/.glassProminent)`).
- 120 Hz SIEMPRE, en todas las apps (nuevas y antiguas): `CADisableMinimumFrameDurationOnPhone` en el Info.plist
  (la plantilla lo trae; `ci_plan.py` y `check_swift.sh` fallan si falta). Juegos con SpriteKit:
  `SpriteView(…, preferredFramesPerSecond: 120)`. `TimelineView(.animation)` sin `minimumInterval` para lo que se
  mueve. Android: modo de pantalla con la frecuencia más alta (la plantilla ya lo pide).
- Fondos con gradientes radiales, nunca `blur` a pantalla completa (mantiene los 120 Hz).
- Lo que se mueve sin parar (bordes que giran, brillos) se anima con una transformación (`rotationEffect` +
  `repeatForever`), no redibujándolo en un `TimelineView`. Si hace falta `TimelineView`, que envuelva solo lo que
  cambia (el anillo del reloj, no la tarjeta de cristal de al lado). Cuentas atrás: guarda la hora de fin y dibuja
  el tiempo desde ella, nunca un estado que cambie cada 100 ms. Los anillos de cuenta atrás los mueve Core
  Animation hasta la hora de fin (`TimedRing` en Ronda), y el número va en un estado que cambia una vez por segundo.
- El fondo de una pantalla, como un cuadro pequeño pintado una vez y estirado (`NightSky` en Ronda). Con `.drawingGroup()`, al
  deslizarse se vuelve a dibujar entero en cada fotograma, siempre uno tarde: sale una franja negra y el hilo principal espera.
- Nunca un `symbolEffect` que se repite, ni un texto, símbolo o degradado que cambia de color poco a poco: se redibujan en cada
  fotograma. Los iconos se mueven con transformaciones; los colores, con copias superpuestas de las que solo cambia la opacidad.
  Tampoco se anima el tinte de un cristal (cambia de golpe): el color se pinta encima y se anima su opacidad.
- Las pantallas que van una al lado de otra (páginas, apartados) se mantienen vivas, y se crean cuando el dedo toca lo que las
  abre, no al soltarlo. Para pocas fichas, un `Layout` normal mejor que una rejilla perezosa.
- Si un apartado es más corto que la pantalla, la lista bajada se cae a su final de golpe, con la cabecera: hay que sujetar su
  altura (`HeldInPlace` en Ronda).
- Una lista sin barra pasa por detrás de la hora y no se lee nada: que se funda con el fondo (`NightVeil` en Ronda).
- Un muelle que rebota se pasa de largo: con `bounce` 0.42, un 10 % del recorrido; con 0.22, un 2 %. Cerca del borde de la
  pantalla, el segundo.
- Nada de guardar en disco en el hilo principal en cada toque (UserDefaults de mazos, historiales): en segundo plano.
- Toques rápidos o de varios a la vez (carreras, reflejos): una vista UIKit con `touchesBegan`, no `onTapGesture`
  (que salta al levantar el dedo y sigue un solo toque).
- Animaciones con `.smooth`/`.snappy`/`.spring` y `sensoryFeedback` (con opción de desactivarlo en Ajustes). Ni
  `contentTransition(.numericText())` ni `symbolEffect`: iOS vuelve a dibujar el texto o el símbolo en cada fotograma. Un número que cambia, con
  `Rolling` (Ronda), y los iconos, con gestos propios.
- Fechas en español: `sentenceCased`, nunca `.capitalized` («Domingo, 15 De Noviembre» está mal).
- Margen lateral de 16 pt; nada de scroll horizontal accidental; prueba los textos largos (Dynamic Type).
- Letra muy grande (los tamaños de accesibilidad): `pruebas.yml` con `letra` = «AccessibilityL» saca así todas las capturas. Lo que hace de
  barra (la cabecera de un juego, los selectores) deja de crecer en `.xxxLarge`, como las barras de iOS; dos botones que no caben uno al lado
  del otro van uno encima del otro (`ButtonRow` en Ronda); en una tarjeta que encoge entera, ningún texto encoge por su cuenta (`fixedSize` en
  vertical); lo que no cabe se desplaza, con los botones siempre a mano; los dibujos llevan su propia letra, y uno que se deja encoger
  (`aspectRatio(contentMode: .fit)`, `GeometryReader`) desaparece si el texto crece: `fixedSize` en vertical.
  La letra de la app deja de crecer en `.accessibility2`, el doble de lo normal (`DisplaySettings` en Ronda): con las tres
  letras mayores se cortan los botones, la carta sale más pequeña (lo de alrededor le quita el sitio) y en Ajustes se parten las palabras.
  Lo que dibuja iOS (el «−» de una lista, los avisos) solo respeta el tope si se pone en la escena antes de que haya ventana (`LetterCap`).
- Una hoja con poco que decir mide lo que dice, y se sabe antes de abrirla (`RulesSheet` en Ronda), con su botón de cerrar.
- Al enfocar un campo de texto, el botón principal no puede quedar bajo el teclado: se envía con `onSubmit`
  o se recoge el contenido de encima.
- No uses `.interactive()` en el cristal de una etiqueta de `Menu` ni de un botón: se queda los toques.
- Barra de pestañas: la nativa de iOS 26 (`TabView` con `Tab`) es Liquid Glass y se puede arrastrar entre pestañas;
  añade `.tabBarMinimizeBehavior(.onScrollDown)` (`.never` con `-uiTesting`) y `sensoryFeedback(.selection)`.
  Nunca una barra hecha a mano en iPhone. En Android, `GlassTabBar` (plantilla): cápsula flotante con lente arrastrable.
- Todo muy cristal: tarjetas con `glassEffect` tintado del color de la pantalla y borde fino, grupos dentro de
  `GlassEffectContainer`, selección que «fluye» con `glassEffectID`, y fondos con varios brillos de color
  (el cristal necesita color detrás para lucirse).
- Componentes de la plantilla (úsalos en vez de reinventarlos): `heroCard` (tarjeta grande arriba con cuenta atrás,
  número gigante o progreso), `IconBadge` (icono con brillo), `ProgressRing`, `StatTile`, `GlassChip`, `EmptyState`,
  `appearAnimation(order:)` (entrada en cascada) y `Greeting`.
- Contraste: texto de color sobre una tarjeta del mismo color va con `.foregroundStyle(tint.ink)` (más oscuro en
  claro, más claro en oscuro), nunca con el tinte tal cual. Revisa las capturas en claro y en oscuro. El gris de las notas que van sobre el fondo,
  con `.quiet`: `.secondary` solo se lee bien dentro de un cristal.
- Modo claro: fondo con un lavado suave de los colores de la app (`Palette.lightTop/lightBottom`), nunca gris plano.
- Apariencia: toda app nueva trae Automático/Claro/Oscuro en Ajustes; los tests sacan capturas de los dos modos.
- Solo se tocan las apps ya entregadas si el usuario lo pide expresamente.

**SwiftUI que da problemas**
- Al pasar de ronda, cambia TODO (datos, turno y fase) dentro del mismo `withAnimation`: lo que se cambia justo antes se
  aplica sin animar, y la carta que sale enseña un instante la palabra o la pregunta de la ronda siguiente.
- Botones y tarjetas de cristal nunca aparecen con `.opacity` a secas: `.pop(calm:)`, `.controls(calm:)` o un movimiento.
- Varias vistas iguales que miran el mismo dato de un `@Observable` mientras algo se mueve: alguna puede quedarse con lo de antes (una ficha a
  media luz, un botón que no responde). Lo pregunta una sola vez quien las lleva y se lo dice a todas; lo que comparten varias pantallas avisa además
  cuando ya ha cambiado (`SaidTwice` en Ronda).
- `.accessibilityHidden(condición)` en algo con cosas dentro: con `false`, iOS destapa todo lo de dentro, también lo que se oculta por su cuenta
  (VoiceOver se paraba en los cielos y las luces de la portada). `.accessibilityHidden(true, isEnabled: condición)`. Y un icono que solo decora
  las palabras de al lado va oculto, o se lee su nombre técnico.
- Las pausas («este botón no responde hasta dentro de medio segundo») se miden con `ContinuousClock`, nunca con `Date`: si alguien atrasa el reloj
  del iPhone, el botón se queda sordo hasta que vuelva a ser la hora de antes.
- `.layoutPriority` nunca en algo que entra y sale con una transición de la app: se la queda ella y no hace nada. En una pila por fuera del `if`.
- Una palabra más ancha que su sitio no encoge, se parte en dos líneas: letras grandes, con `WholeWords` (Ronda).
- Una sola animación por cambio. Si va en `withAnimation`, no añadas alrededor un `.animation(_:value:)` con otra curva: la tarjeta
  y el hueco de los botones se mueven a ritmos distintos y tiembla. Y un `.animation(_:value:)` dentro de una sección no mueve lo
  que tiene debajo (salta): anima donde cambia el dato.
- El modo de bajo consumo apaga los brillos y lo que se mueve solo, nunca las transiciones: esas solo se quitan con «Reducir
  movimiento» o con Animaciones → Sin.
- Una animación implícita se apoya en la causa (la opción elegida, el dedo), nunca en una medida (`value: rect`): al abrir una hoja,
  la primera medida también es un cambio, y la lente entra «buscando su sitio».
- Lo que crece desde el suelo (barras, podios) necesita un hueco fijo con la altura final y `alignment: .bottom`; si solo se anima
  `frame(height:)` dentro de un `VStack`, crece hacia abajo.
- «Intro» en un `TextField` de una línea cierra el teclado, y volver a enfocar lo hace botar. Para escribir varios seguidos:
  `axis: .vertical` y tratar el salto de línea en `onChange`. Al salir de la pantalla, `endEditing(true)` antes de cambiarla.
- El cristal tarda más de medio segundo en pasar de claro a oscuro, y lo demás cambia al instante: encima va una foto de la pantalla
  que se desvanece (`ScreenMelt` en Ronda).
- Los efectos que dependen del sitio en la lista (`scrollTransition`) se ven también en reposo: con desplazamiento, la última fila
  queda más separada que las demás.
- Dentro de un `GlassEffectContainer`, el cristal sigue a su vista cuando se MUEVE, pero no cuando se ENCOGE (`scaleEffect`,
  `scrollTransition` con escala, un estilo de botón que encoge): asoma un segundo borde por abajo y por la derecha. Ahí solo
  desplazamientos y cambios de tamaño reales; los botones, con `GlassKeyStyle` (se hunden y se encienden, como en Ronda).
- Dentro de un `GlassEffectContainer`, todo lo que va encima del cristal (borde, brillo, números) se pone ANTES de `glassEffect`: lo
  que se superpone después se dibuja debajo y no se ve.
- Nada de cristal en las filas de una `List`: la fila le corta la sombra. Van pintadas.
- Una vista con una animación propia que empieza más tarde que la de su grupo (la medalla de un podio) necesita `.geometryGroup()`
  para moverse con él.
- Una marca de selección son dos símbolos superpuestos, no `contentTransition(.symbolEffect(.replace))`, que se queda a medias.
- Un juego abierto con el zoom nativo se cierra con un gesto (deslizar, pellizcar): `interactiveDismissDisabled` lo impide
  mientras hay una ronda en juego.
- Los brillos y sombras con margen negativo agrandan lo que VoiceOver y los tests creen que mide la vista: `accessibilityHidden`.
- En un `ForEach`, los ids no pueden repetirse dentro del mismo contenedor (p. ej. huecos de calendario
  `0..<lead` y días `0..<30`): usa ids negativos o distintos, o faltarán celdas.
- No cierres un `fullScreenCover` para abrir otro enseguida: cambia el contenido dentro del mismo (`.id(...)`). Y si se abre con el zoom nativo, que
  su `item` no pase nunca de una cosa a otra: con dos toques seguidos, uno mientras lo anterior aún crece o se encoge, iOS cierra la app. Lo que se
  toca entretanto espera a `onDismiss` (`HomeRoute` en Ronda).
- Con varios dedos sobre un juego que se cierra con el zoom nativo, iOS puede darlo por cerrado y dejar su pantalla puesta, vacía y transparente: la
  portada se ve y no contesta. Quien lo abre mira después si sigue ahí (`presentedViewController`) y la quita (`HomeRoute.clearTheWay` en Ronda).
- Nada de `LazyVGrid` ni `LazyVStack` en una pantalla que se anima, ni un `ForEach` dentro de un `ViewThatFits`: SwiftUI les pide las celdas desde otro
  hilo y Swift 6 cierra la app. Un `Layout` propio (`EvenGrid`, `ScrollsIfNeeded` en Ronda).
- Un `accessibilityIdentifier` en un contenedor tapa los de sus hijos: añade antes `.accessibilityElement(children: .contain)`.
- `Activity` (ActivityKit) no es `Sendable`: búscala por id dentro de `Task.detached`.
- Swift 6 estricto: estado de la app en clases `@Observable @MainActor`; nada mutable global sin aislar.

**Lógica y contenido**
- Todo lo que pueda ir en `<App>Kit` va ahí, con tests en `<App>Tests` (Swift Testing).
- Contenido escrito a mano: sin duplicados, opciones distintas entre sí, sin respuestas ambiguas. Un test lo verifica.
  Con miles de cartas, además: corrector ortográfico, y comparar cada una con las demás por palabras (las que repiten idea no son iguales
  letra a letra, y el test no las ve).
  Para eso está `tools/ronda_cards.py`: `ideas <archivo>` ANTES de meter cartas nuevas (enseña las más parecidas a cada una), `pairs --new <commit>`
  después, `marks` (tildes y signos), `swap` (cambia una por otra sin que varíe la cuenta, y la quita de las listas de menores) y `count`. Con
  `--model` compara también por lo que significan, y ve las que dicen lo mismo con otras palabras.
- Cartas de «Yo nunca» (Ronda): cortas, creíbles y que den que hablar («¿con quién?»). Al usuario no le gustan las rebuscadas (la del telefonillo), las sosas
  ni la misma idea en veinte sitios: más vale quitar que rellenar. Están todas en `CardBankNever.swift`.
- Cartas de Ronda: hasta 9 palabras en Mímica y 7 en En la frente; «Yo nunca» sigue con «he» o «me he»; ninguna mitad de un dilema en dos cartas;
  en Hot nada gráfico, nada que suene a niños y nada sin consentimiento; en Normal nada de alcohol ni ligues (también la juegan menores), salvo en
  «Fiesta», que es solo para adultos. Lo vigilan los tests, y `check_swift.sh` no: pasa `run_logic_tests.sh` después de tocar una carta.
- Aleatoriedad reproducible con semilla (`SplitMix`) cuando todos deben ver lo mismo (retos diarios, planes del día).

**Tests de interfaz**
- Hereda de `UITestCase` (generado): `launch`, `waitFor`, `tap`, `enter(…, submit: true)`, `snapshot`.
- Flags de test: `-uiTesting` (datos limpios en memoria) y otros propios (`-seedHistory`, `-revealAnswers`…)
  para sembrar datos de capturas o marcar respuestas. Nunca afectan a un arranque normal.
- La barra de búsqueda flotante de iOS 26 puede tapar elementos: ábrelos por búsqueda o desplázate.
- Antes de tocar una ficha de una lista, tráela entera a la pantalla y espera a que la lista se pare: en un borde, el toque cae en
  la de al lado. Y comprueba que se ha abierto esa.
- Cierra las hojas con su botón (con identificador), no con gestos.
- `snapshot` espera medio segundo para no capturar transiciones a medias.
- En la CI las capturas se sacan con la app quieta, y lo que solo pasa con las animaciones en marcha no sale en ellas (la frase cortada de La Bomba).
  Antes de entregar, `pruebas.yml` con `vivo` las saca con todo en movimiento (Ronda), con `repaso` iOS dice en cada una lo que ve mal él mismo, y con
  `iphone` («opaco negrita contraste») se ve la app en un iPhone con esos ajustes suyos puestos, que en iOS 26 usa mucha gente. Con `modelo` («iPhone SE
  (3rd generation)») se pasan en otro iPhone: el más pequeño enseña lo que en el 17 Pro cabe por los pelos.
- La CI repite una vez un test de interfaz que falla (`-retry-tests-on-failure`): un fallo que se repite es un error real.
- Si un trabajo de la CI sale «cancelled» sin pasos, GitHub no encontró un Mac: relánzalo, no es un fallo del código. Cada trabajo tiene tres
  turnos: al pedirlo, a los 5 minutos justos y a los 10; a los 15 se da por perdido. Lo que antes lo consigue es esperar al segundo turno y, si
  tampoco, cortarlo y volver a pedirlo (otro primer turno). A la vez, nunca más de tres.
- Para pasar solo unas pruebas y leer todo lo que dicen sin esperar a la CI entera: `pruebas.yml`, a mano (`cuales`: «RondaTests/PassageTests»).
  No cortes una prueba de la CI para leer su registro: sus pasos siguen a pesar del corte, y a los cinco minutos GitHub la cierra sin guardarlo.
- Si la app se cierra sola en una prueba, el registro dice en qué línea («Por qué se ha cerrado»: `WhyItClosed` en Ronda para las de interfaz, `LastWords`
  para las de lógica). En la CI está en `por-que-se-ha-cerrado.txt`, con las capturas; los artefactos de `film.yml` y `profile.yml` traen el informe del
  sistema (`<App>-*.ips`). No lo des por cosa del Mac sin leerlo.
- No metas llamadas que modifican estado dentro de `#expect`.
- Antes de entregar una app, «manos al azar»: `MonkeyTests` (Ronda) toca donde sea, varias veces por segundo, mientras todo está aún en movimiento. En
  quince minutos encontró un cierre que ninguna otra prueba había visto. Se piden por su nombre en `pruebas.yml`.
- Una prueba que no falla sin el arreglo no prueba nada. Con `sin` (el número entero del commit del arreglo), `pruebas.yml` compila la app sin él y pasa
  las pruebas de ahora.

**Android (Compose)**
- El texto fuera de un `Surface` usa `LocalContentColor`: en temas oscuros proporciónalo en blanco (el tema generado
  ya lo hace) o saldrá negro sobre fondo oscuro.
- Etiquetas de test con `Modifier.testTag("pantalla.cosa")` y `useUnmergedTree = true` al buscarlas.
- Avanza el reloj de Compose (`mainClock.advanceTimeBy`) antes de cada captura para que las animaciones terminen.

**Entrega**
- IPA sin firmar desde la CI (se instala con Sideloadly/AltStore). Un widget no puede leer los datos de la app
  sin App Group (que la instalación con Apple ID gratuito no conserva): diseña widgets que no dependan de ello
  o dilo claramente.
- Sé honesto en el resumen: qué se ha probado (CI, simulador) y qué no (iPhone real).
