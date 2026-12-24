# Que una app de SwiftUI vaya fluida: lo que se ha medido

Lo aprendido puliendo Ronda con vídeo fotograma a fotograma y con un medidor del hilo principal. Las reglas cortas están en `CLAUDE.md`;
aquí está el porqué y el componente de Ronda que ya lo resuelve (`Ronda/Ronda/DesignSystem/`). Tiempos de la CI: sirven para comparar, no
son los de un iPhone.

## Cómo se mira
- **La película** (`film.yml`) salta en el tiempo: saca todos los fotogramas con `-vf setpts=N*10 -fps_mode passthrough -enc_time_base 1/600`
  y dale a cada uno su hora con `ffprobe -show_entries packet=pts` (ordenadas). Así se ve lo que cambia en un solo fotograma.
- **El medidor** (`profile.yml`, línea «medidor: testA testB»; vale con los recorridos de la película) apunta cada toque, cada pasada larga del
  hilo principal, cada capa que se dibuja y qué cambios (rasgos, tinte) llegan a una pantalla entera: `tools/meter_report.py <carpeta>`. En qué
  se va cada pasada larga: `tools/profile/pass_report.py`. Un medidor que apunta la pila en cada cambio frena lo que mide.
- **El banco** (línea «banco: test…»; `RondaTests/Workbench.swift`) dice cuánto tarda cada pieza en salir. Compara solo dentro de una misma
  pasada: la misma pieza varía el doble según el procesador que le toque.
- **Otro iPhone** (`device.yml`, el SE): los tests de interfaz en la pantalla más pequeña.
- Una prueba cancelada sigue ocupando su Mac (sus pasos llevan `if: always()`): `gh api -X POST repos/<repo>/actions/runs/<id>/force-cancel`.
- Los tests de lógica, sin copias del simulador (`parallelizable = "NO"` en el scheme): con ellas tardan más y pueden pasarse dos veces.
- **Preguntarle a una vista dónde está puede mentir**: lo que SwiftUI mueve desde su hilo lo pone directamente en la pantalla, y la vista no se entera
  hasta que se para (una carta que se iba parecía quedarse a un tercio del camino). En un test, algo que gire dentro de un cristal obliga a que todo
  pase por el hilo principal (`PassageTests.Beat`).
- **Manos al azar** (`MonkeyTests`, a mano con `pruebas.yml`): diez dedos cada tres segundos en cada juego, con todo a medio moverse. Lo que pueda
  cerrar la app la cierra ahí, y dice con qué toques.
- **Quien reproduce los dedos en una prueba se salta los ratos sin ninguno en la pantalla**: dos toques separados medio segundo, mandados juntos, caen
  pegados. Lo que viene después de una pausa se manda aparte, a su hora (`atOnce` en `MonkeyTests`), y nunca antes de un cuarto de segundo desde que
  se levantó el último: hasta entonces no hace caso. Y cada dedo que baja con otro ya puesto toca además su sitio un instante al principio.
- **Mientras una hoja nativa se va, iOS no da a la app ningún dedo**: la hoja deja de verse a los 0,35 s de cerrarla y los toques se pierden hasta los
  0,7 s. No los oye ni un reconocedor en la ventana ni otra ventana puesta encima (medido): no hay nada que arreglar en la app. Un juego abierto con
  el zoom sí deja pasar los dedos mientras se encoge.
- Un gesto de cerrar que cruza media pantalla en menos de un cuarto de segundo (unos 1.900 puntos por segundo) no cierra nada: iOS no lo toma por un
  gesto. En una prueba, 0,2 s para una quinta parte de la pantalla.
- El **primer** paso de oscuro a claro, en el simulador, espera más de un segundo a que Metal compile lo que un iPhone ya trae compilado, y el vistazo que
  XCTest echa a una página larga deja parado lo que se movía otros tres y medio. No es la app: se mira en el segundo cambio.

## Lo que se repinta sin que nadie lo pida
- **Números**: `contentTransition(.numericText())` dibuja el texto en cada fotograma (era el 92 % de lo que se dibujaba jugando) → `Rolling`.
- **Cualquier texto, color o símbolo que cambia dentro de una animación** se funde solo, repintándose hasta que termina →
  `.contentTransition(.identity)` en la raíz de cada pantalla (`displaySettings`).
- **Símbolos**: ni `symbolEffect` de una vez ni un símbolo que se convierte en otro. Gestos propios con transformaciones (`iconMotion`), y
  `.phrase(symbol)` para cambiarlo.
- **Un icono que se mueve donde el cristal lo rodea** (una ficha de un `GlassEffectContainer`, un botón `.glassProminent`): movido por SwiftUI, cada
  fotograma lo monta el hilo principal (43 ms cada gesto en la CI). Que lo mueva Core Animation (`LivingIcon`): 4 ms, y ninguno.
- **Lo que nunca se para** (la llama de un selector) tiene que ser barato. SwiftUI vuelve a pintar el símbolo en cada tamaño y en cada inclinación: 178 ms
  de procesador por segundo en la CI, con la portada quieta y nadie tocando nada. Con Core Animation (`Burning`, `LivingFlame`), uno. Se ve en la
  película: fotogramas sin parar en una pantalla en la que no cambia nada.
- Un símbolo pintado aparte no cae solo en su sitio: `Image(systemName:)` mide de alto lo que se dibuja y UIKit da a todos el alto de una línea de
  texto. Centrado queda hasta 1 pt más abajo: se casan por la línea base (`baselineOffsetFromBottom`). Y los `paletteColors` de UIKit no valen al
  pintarlo a mano (sale todo del color de la app): esos los pinta SwiftUI con `ImageRenderer`.
- **Colores que se convierten en otros**: dos copias superpuestas y solo cambia la opacidad (`LensTone`, `TwoToneCard`, `iconInk`). De un color
  nuestro a uno del sistema, además, el símbolo desaparece un instante. De un relleno liso a un degradado, igual: es otra capa.
- **Bordes en degradado** (`strokeBorder` con `LinearGradient`): los pinta enteros el procesador (10 ms cada uno en la CI) → `Rim`, un cuadro
  pequeño estirado. **Varias capas de degradado que nunca cambian** (placa de un icono, vista previa) → un cuadro pintado una vez (`Easel`,
  `Album`). `.drawingGroup()` nunca en lo que gira o aparece a menudo.
- Lo que se pinta a mano una sola vez (`Easel`, `Rim`) mezcla los colores **como iOS: en Oklab**, y cada color cuenta según su opacidad
  (`[Color].blended()`). En sRGB, el centro de un degradado de cian a violeta sale apagado al lado de los que dibuja SwiftUI.
- **Anillos** (`.trim` animado) y **luces que giran**: que los mueva Core Animation (`TimedRing`, `LivingRim`). Quietos en los tests, que
  esperan a que nada se mueva.
- **Un valor del entorno** que llega a toda una pantalla vuelve a dibujar todos sus textos. Lo que cambia a menudo va en un objeto `@Observable`
  que se pasa una vez y solo lee quien lo usa (`Hush`, `PageTurn`, `GlassKeyPress`).
- **Luces redondas** en un marco más estrecho terminan en una raya → `SoftLight`. Una cápsula estirada termina cuadrada → `FillBar`.

## Mover
- `.offset`, `.scaleEffect` y `.move(edge:)` avisan en cada fotograma a todo lo que llevan dentro. Lo que entra, sale o se pulsa mueve solo su
  dibujo: un único `GeometryEffect` con `.ignoredByLayout()` (`.posed`, `.pose`, `PageShift`). **Nunca** en un cristal que está dentro de un
  `GlassEffectContainer`: ahí, `.offset` de verdad.
- Lo que entra y sale, con una `Transition` propia: una pose y una opacidad para los dos sentidos, cada una con su ritmo
  (`transaction(_:body:)`), como `Passage`. `asymmetric` + `combined` + `animation` cuelga los dos sentidos de cada vista que algún día podría
  irse, también mientras está quieta. Un test la vigila (`PassageTests`): una vista de UIKit dentro dice en cada fotograma dónde se dibuja.
  iOS se queda con el TIPO de transición que tenía la vista al hacerse: si luego se le da otro, se va de golpe. El mismo tipo, con otros valores.
- Un giro 3D de 90° justos no tiene inversa y SwiftUI dibuja la vista plana, de frente: ese fotograma, fuera de la pantalla (`FlipEffect`).
- Las opciones de un selector con lente, todas igual de altas: si la lente cambia de alto, su cristal se rehace en cada fotograma.
- **Arrastrar algo a otro sitio**: `.onDrag` levanta una foto de la ficha sin nada de lo que lleva encima del cristal (una tarjeta vacía), tarda en
  arrancar y le pone el «+» verde de copiar. `GameReorder`: un reconocedor propio en la lista (0,4 s quieto), una copia pintada que sigue al dedo
  solo con su dibujo, y los demás cambian de sitio con su `Layout`, que apunta dónde queda cada hueco (`PlaceMap`). Medir las fichas con
  `onGeometryChange` no vale: mientras se mueven da sitios intermedios, y dos vecinas se cambian una y otra vez.
- **Nada que SwiftUI fabrique a última hora con un `ForEach` dentro, en una pantalla que se anima**: ni `LazyVGrid` ni `LazyVStack`, ni las alternativas
  de un `ViewThatFits`. Mientras algo se mueve, SwiftUI coloca la pantalla desde un hilo suyo y pide las celdas desde ahí: Swift 6 ve que no es el
  hilo principal y cierra la app. Pasó un segundo después de acabar una ronda (dos veces: primero la rejilla, luego el `ViewThatFits`), y solo desde
  que ya nada ataba esa pantalla al hilo principal: cuanto más fluida va una app, más fácil es. Un `Layout` propio (`EvenGrid`), `ScrollsIfNeeded` para
  lo que puede no caber, y en un `ViewThatFits`, solo textos e imágenes (tampoco una vista nuestra que lleve un `ForEach`, como `Rolling`).
  Lo vigila `whatMovesIsLaidOutAwayFromTheMainThread`, que estira y encoge cada juego. De red de seguridad, la versión que se entrega se compila con
  `-disable-dynamic-actor-isolation` (solo en Release: en las pruebas tiene que saltar). Un arreglo así se da por bueno cuando la película termina el
  recorrido que se cerraba, no antes.
- **SwiftUI pide el `body` de una `Transition` desde un hilo suyo** mientras nada de la pantalla necesita el principal. Un trozo de código que tenga que
  ejecutar él ahí dentro (`MiReparto { content }`) va atado al hilo principal; Swift 6 lo comprueba y cierra la app. Dentro de una transición, solo
  modificadores, o una función nuestra que ejecute ese trozo ella misma (`paced`). Lo vigila `everyWayMayBeAskedForFromAnyThread`.
- La lista que sigue sola cuando se lleva algo al borde: el latido lo da SwiftUI (`EdgeBeat`, un `TimelineView`). Con un `UIUpdateLink` puesto a
  mitad de un toque, iOS cerraba la app.
- Un `frame` que crece se coloca una sola vez: a partir de ahí, SwiftUI solo mueve lo dibujado. Para que lo de dentro se recoloque en cada fotograma, el
  tamaño tiene que salir de un `Layout` animable.
- Los colores que cambian de una página a otra siguen al dedo (`onScrollGeometryChange` en un objeto que solo leen ellos).
- Al cambiar de claro a oscuro, sin `withAnimation`: todos los textos se funden debajo de la foto que se desvanece. Y un cuarto de segundo después del
  toque, con la lente ya en su sitio: la app entera se rehace de una vez y, mientras, no se mueve nada. Todo a la vez, el dedo se quedaba sin respuesta.

## Lo que cambia en su sitio
- Una frase (`.phrase(valor)`): la vieja se va antes de que suba la nueva. `contentTransition(.opacity)` deja leer las dos a la vez y, con
  degradado, corta la vieja a la anchura de la nueva. Las cuentas atrás con degradado, `.monospacedDigit()`, por lo mismo.
- En un `ViewModifier`, `content.id(valor).transition(…)` da también a la copia que se va el contenido nuevo: la vista concreta, dentro de una
  `View`.
- Lo que ocupa el sitio de otra cosa entra con `.swap(calm:)`. Si hay que verlo YA («¡TOCA!»), lo viejo se quita de golpe: `removal: .identity`.
- Lo que sale de un `ZStack` se va al fondo mientras sale: `.zIndex(1)` si tiene que pasar por delante.
- En un `Layout` propio, lo que se va cuenta como una vista más hasta que termina: cambiar una celda por otra, con `.transition(.identity)`.
- Un tablero centrado con un texto de una o dos líneas se mueve en cada turno: `RoomFor` guarda el hueco del más largo.
- **Quien se queda con lo de antes.** `@Observable` avisa de que algo VA a cambiar, no de que ha cambiado, y avisa a quienes lo miran de uno en uno. Si
  entre el aviso y el cambio SwiftUI, que está dibujando lo que se mueve, le pregunta a una vista cómo es, la vista contesta con lo de antes, y su aviso ya
  ha pasado: se queda así hasta el cambio siguiente. Una de cada tres invitaciones dejaba una ficha de las propinas a media luz, y no se podía tocar. Lo
  que varias vistas iguales tienen que saber a la vez lo pregunta una sola, quien las lleva, y se lo dice a todas; y todo lo que se comparte lo vuelve a
  decir cuando ya ha cambiado (`SaidTwice`: `var page = 0 { didSet { said(\.page) } }`). Lo vigila `HeardTests`, que lee el código.
- **Lo que se funde encima de algo igual** (la ficha que aterriza en su sitio), con `.compositingGroup()`: SwiftUI apaga cada capa por su cuenta, y durante
  un instante las palabras y los iconos se ven a tres cuartos aunque debajo ya estén los mismos. Parece un parpadeo.

## Abrir y cerrar
- El trabajo de abrir se reparte por todo el árbol: lo que ayuda es que haya menos vistas y menos modificadores, o hacerlo antes o a trozos. Una
  pantalla larga: primero lo que se ve, y el resto cuando ya está quieta (`TileSupply`, `SettingsView`), a trozos de tres o cuatro cosas: casi todo
  lo que cuesta añadir algo es volver a colocar lo demás, y de una en una se paga cada vez (9 fichas: 314 ms de una en una, 175 de tres en tres y 86
  de golpe).
- **La primera vez que se abre algo cuesta el doble o más** (Swift busca los tipos, iOS lee símbolos y letras). Se ensaya mientras nadie toca la
  portada (`Rehearsal`): cada pantalla se mide en un `UIHostingController` que no está en ninguna ventana, y luego se abre como si fuera la
  segunda vez (Ajustes, de 1,8 a 0,7 s de procesador en la CI). Hay que pedirle el tamaño (`sizeThatFits`): solo con crearlo, SwiftUI no hace nada. En
  trozos pequeños, y lo que usan todas va primero, solo. De una lista larga bastan dos filas: con las 18 de «Juegos visibles», 300 ms seguidos.
- Lo que se prepara de antemano se para **en cuanto un dedo toca la pantalla**, no cuando la lista se mueve (`Fingers`): entre una cosa y la otra
  caben cuatro ensayos, y la ficha que se quería levantar llega tarde.
- Lo que despierta a otro servicio del iPhone, fuera del hilo principal: solo preguntar a `CMMotionManager` si hay sensor paraba la pantalla entre
  0,3 y 4 s al abrir un juego (`TiltSensor`, con su `actor`).
- Dos fases que enseñan la misma tarjeta (antes y después de revelar) van en el mismo `case`: en dos, SwiftUI la quita y pone otra igual, aunque el
  `.id` no cambie.
- Al abrir y al cerrar una hoja, iOS cambia un rasgo interno del cristal en la pantalla de debajo: cada cristal se rehace, y los textos que rodea se
  vuelven a dibujar. Es cosa suya: 9 ms si debajo no hay cristal, 90 con 16 fichas en un `GlassEffectContainer` y 180 con 16 cristales sueltos.
  El tinte sí se puede sujetar (`KeepsItsTint`), pero solo en la pantalla de debajo de todas.
- Al terminar de cerrarse una hoja, iOS la desmonta entera de una vez y no se entera del siguiente toque hasta que acaba: cuanto más larga es la
  página, más tarda. En cuanto empieza a irse (`FarewellWatch`; SwiftUI no lo dice hasta que se ha ido) se le quita, por partes, lo que no está a la
  vista: el final de Ajustes pasó de 250-300 ms a 165.
- Antes de abrir una hoja con un campo enfocado debajo, `endEditing(true)`: al cerrarla, el teclado vuelve y descoloca el fondo.
- La neblina que iOS pone bajo la barra de una hoja se calcula en cada fotograma y, al pasar de oscuro a claro, se queda oscura:
  `scrollEdgeEffectHidden` y un velo propio (`nightPage`).

## Que nada se corte ni se mueva de su sitio
- En una pantalla «título · contenido · botones», un contenido que no cabe (nombres largos, letra grande, iPhone SE) empuja el título detrás del
  reloj: `.frame(minHeight: 0, maxHeight: .infinity)` en el contenido y, donde pueda pasar, un `visualEffect` que lo encoge lo justo
  (`FitsBetween`).
- Con poca altura, los textos se quedan en una línea con puntos suspensivos: `.fixedSize(horizontal: false, vertical: true)` en los que mandan y
  `.layoutPriority` en lo que cede con `Spacer`. `minimumScaleFactor` encoge también por falta de ALTURA.
- **Un `frame` con mínimo y sin máximo dice que mide lo que le ofrecen, aunque lo de dentro no quepa**: con letra muy grande, el texto se salía por los
  bordes de la tarjeta y nadie encogía el conjunto, porque nadie lo sabía → `.atLeast(260)`, un `Layout` que nunca dice menos de lo que mide lo que lleva.
- **Un texto de dos líneas con un efecto encima (`offset`, `scaleEffect`, una transición) puede quedarse en una para siempre**: iOS redondea a píxeles
  enteros dónde empieza y dónde acaba lo que el efecto mueve, y en dos de cada cien sitios le da un píxel menos del que pide. `asMeasured()`, un
  `frame` que no dice nada, le vuelve a ofrecer el sitio del principio (`posed()` y `Passage` ya lo llevan). Un `Layout` propio también vale, pero se
  queda con la alineación de lo que lleva dentro. Lo vigila `WordsTests`. En las capturas de la CI, con la app quieta, no se ve.
- **Ese `frame` se queda con la prioridad de lo que lleva dentro**: un `.layoutPriority(2)` en algo que entra y sale con una transición de la app no
  hace nada, y un `Group` por fuera tampoco vale, porque también acaba dentro de la transición. La pide una pila que no se va:
  `ZStack { if let carta { … .transition(…) } }.layoutPriority(2)`. En ¿Qué prefieres? el rótulo cogía el doble de lo suyo y las opciones, lo mínimo.
- **Una palabra más ancha que su sitio no encoge: se parte** («velocirrap», «tor»). `minimumScaleFactor` es para cuando faltan líneas, no anchura.
  `WholeWords` mide el mismo texto con una palabra en cada línea (no se ve nunca), coloca la frase así de ancha y un `visualEffect` la deja en su
  sitio. Sin estados ni `UIFont`: con cualquier letra y en la misma pasada. En letras enormes les pasaba a siete de cada cien palabras.
- Una lista de cosas de cualquier largo («Un tanga», «Un guitarrista que te dedica la canción») no va en columnas: `Flow`, cada una con su ancho.
- Un número no empieza una línea lejos de su palabra («…y esa persona bebe» / «1.»): espacio que no se parte (`tied`; `WholeWords` ya lo pone).
- Una frase suelta ocupa dos líneas con letra grande y entonces se va a la izquierda: `.multilineTextAlignment(.center)` en el armazón.
- Un resultado que sale encima de la zona de juego no puede tapar lo elegido, ni encoger esa zona: se busca el hueco (`FingerPick.clearSpot`).
- Los símbolos más altos que su línea estiran el botón: `.padding(.vertical, -6)`.
- Dónde está una lista se lee en su `UIScrollView` (`ListAnchor`): lo que da `onScrollPhaseChange` al pararse va unos 20 pt por detrás.
- Si el contenido de una lista encoge dentro de un `withAnimation`, su altura sigue el muelle, que se pasa: `.animation(nil, value:)` en el
  `ScrollView`, no en lo que lleva dentro.

## Cristal
- **El cristal, detrás de lo que lleva** (`.background { Color.clear.glassEffect(…) }`) **y nunca alrededor** (`contenido.glassEffect(…)`). Todo lo que
  se mueve dentro de un cristal, por pequeño que sea (una llama, un icono que saluda), obliga al hilo principal a montar cada fotograma de la
  pantalla entera: 37 ms de cada segundo en la CI, contra 1 si el cristal está detrás, al lado o encima. Da igual que sea `Glass.identity`, y ni
  `compositingGroup` ni `geometryGroup` lo evitan. Lo que mueve Core Animation (`LivingRim`) no cuenta. En Ronda lo hace `glassPane`.
- La excepción es un `GlassEffectContainer`, que pinta sus cristales por encima de lo demás que tenga dentro: ahí cada cristal rodea lo suyo
  (`GlassGroup` lo avisa por el entorno). A cambio, abrir y cerrar una hoja encima cuesta la mitad que con los cristales sueltos.
- **Nunca cristal sobre cristal**: lo que va encima de una tarjeta (un selector, un campo) se pinta como una ranura (`GlassPane` lo sabe por
  `\.onPane`). La única que se levanta es la lente, y de día su cristal `.clear` sale blanco sobre el carril claro: su toque de color va encima.
- Con el cristal detrás, iOS ya no refuerza los textos flojos (`.secondary`) que van sobre él, y de día casi no se leen: tinta propia (`.quiet`).
- Apagar el cristal de debajo (`Glass.identity`) mientras se abre una hoja ahorra un tercio de lo que cuesta; que no haya cristal, el 90 %.
- Sobre cristal, una forma rellena de `.primary` o `Color.primary` sale como un velo casi invisible (un texto no): un color propio que cambie
  con el modo (`Neon.mark`).
- El cristal de lo que se marca lleva siempre el mismo tinte y el color se pinta encima: en un `GlassEffectContainer`, cambiar uno hace
  parpadear a sus vecinos.
- Un botón `.glassProminent` que pasa de apagado a encendido toma su color al instante, pero el texto sigue blanco un tercio de segundo: el que
  espera a que se elija algo va pintado (`BigButton(waits: true)`).
- El cristal pequeño cambia de claro a oscuro a la vez que lo demás (medido con fotos: la fila, «Listo», la tarjeta y la página, en la misma foto). Si
  una prueba dice que llega tarde, es ella: mirar el árbol de accesibilidad para la app un par de segundos. Se cronometra solo con fotos.
- Un cristal que no toca ver, dentro de un `GlassEffectContainer`, se saca de la pantalla con un `.offset` de verdad. Con `.opacity(0)` sigue
  costando, y el grupo entero se compone aparte.
- `foregroundStyle` con dos o tres niveles en un contenedor pone los símbolos de dentro en modo paleta (cada capa, de un color): un nivel, y el
  tono apagado con un estilo propio.

## Que se lea de día y de noche
- Las capturas de la CI son casi todas de noche, y lo blanco que ahí luce se pierde sobre un fondo claro (la flecha de la ruleta, el aro de un dedo).
  `pruebas.yml` con «claro» pasa las mismas pruebas de día: `gh api -X POST …/pruebas.yml/dispatches -f ref=main -f 'inputs[claro]=true'
  -f 'inputs[cuales]=RondaUITests/RondaUITests'`. Lo que tiene que destacar sin ir sobre un color, en `Neon.mark`.
- **No todos los colores pesan lo mismo**: con la misma rebaja, el violeta y el rojo se leen de sobra (7 a 1) y el lima se queda en 2,9 a 1. `Color.ink` y
  `gradientText` quitan a cada uno la luz que le sobra, y los rótulos pequeños llegan todos a 4,5 a 1.
- **De noche pasa al revés**: el violeta, el rojo y el magenta tienen casi tan poca luz como la tarjeta de su mismo color, y un rótulo pequeño se
  quedaba en 2,5 a 1. `gradientText(…, small: true)` les pone el blanco justo para pasar de 4 a 1. En letras grandes no hace falta, y perderían el neón.
- **El gris de iOS (`.secondary`) solo tiene fuerza dentro de su cristal**: sobre el fondo claro se queda en 3,4 a 1, y las notas y las pistas son lo más
  pequeño de cada pantalla. Un solo gris propio para todo (`.quiet`, 5,4 a 1), más fuerte aún con «Aumentar contraste».
- Lo que va sobre algo que siempre es oscuro (el dorso de una carta, la arena de un duelo) lleva los colores de la noche también de día.
- Para medirlo, una captura de la CI: el papel es el color que más se repite en el trozo del rótulo, y la tinta, el más alejado de él.

## Toques
- `onTapGesture` se rinde si el iPhone está ocupado entre que el dedo baja y sube: un selector perdía toques. Un reconocedor propio (`SteadyTap`)
  no.
- Un iPhone ocupado oye tarde, y varias cosas a la vez: el final del recorrido puede llegar junto con el dedo que se levanta. Lo que sigue a un dedo
  acaba **donde se ha soltado** (`touchesEnded`, `onEnded`), no donde se le vio por última vez, y un reconocedor de toques mira si se ha
  levantado lejos de donde cayó. Se prueba con un dedo de mentira (`FingerTests`), sin preguntarle al reconocedor por su `state`.
- En los tests de interfaz, el dedo que trae una ficha a la pantalla va con `withVelocity: .slow` y se queda quieto 0,3 s antes de soltar. No te
  fíes del desplazamiento automático de `tap()`: en una pantalla pequeña mueve la lista y falla el toque.
