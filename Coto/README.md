# Coto Dorado

Juego 3D en vertical de caza y negocios. Cazas animales, la carne se apila en tu espalda, la llevas a tus negocios, atiendes la cola de clientes y con el dinero desbloqueas zonas, mejoras y ayudantes.

<p>
<img src="docs/screenshots/02-creator.jpg" width="200"> <img src="docs/screenshots/07-hunting.jpg" width="200"> <img src="docs/screenshots/18-boss.jpg" width="200"> <img src="docs/screenshots/16-river.jpg" width="200">
<img src="docs/screenshots/19-snow.jpg" width="200"> <img src="docs/screenshots/09-business-panel.jpg" width="200"> <img src="docs/screenshots/04-town.jpg" width="200"> <img src="docs/screenshots/08-business.jpg" width="200"> <img src="docs/screenshots/20-shop.jpg" width="200">
</p>

## Cómo se juega
- **Muévete** arrastrando el dedo por cualquier parte de la pantalla; el joystick aparece bajo el pulgar. Pellizca para acercar o alejar la cámara.
- **Caza sola**: disparas automáticamente al animal más cercano que esté a tiro. La carne y las pieles saltan a la mochila de la espalda, donde se apilan y se balancean al andar.
- **Vende**: ponte detrás del mostrador de un negocio. Descargas la mercancía en la mesa, el cocinero la prepara y los clientes de la cola la compran. Los billetes se van apilando junto a la caja y vuelan hacia ti.
- **Compra pisando carteles**: el dinero va saliendo poco a poco hacia el cartel de una verja (zona nueva) o de una obra (negocio nuevo).
- Una **flecha dorada** en el suelo te indica siempre adónde ir: la misión actual o, con la mochila llena, el negocio donde descargar.

## Qué incluye
- **6 zonas**: Pradera, Bosque, Río, Sabana, Montaña y Nieve, cada una con su terreno, vegetación y clima (hojas, motas de polvo, nieve).
- **10 animales con su propio comportamiento**: zorro, cierva, ciervo, lobo, antílope, búfalo, llama, alce, reno y lobo ártico.
  - Unos pastan y huyen, como el zorro, la cierva, el antílope o el reno.
  - Los lobos atacan en cuanto te ven.
  - Otros embisten si les disparas, como el ciervo, el búfalo, la llama y el alce.
- **3 jefes** con barra de vida y embestida anunciada: el Lobo Gigante (ojos rojos), el Búfalo de Hierro y el Alce Dorado.
- **4 negocios**:
  - Carnicería, que hace filetes.
  - Asador, que hace hamburguesas.
  - Peletería, que hace abrigos.
  - Chiringuito, que hace pescaíto frito.
  - Cada uno tiene cocinero, cola de clientes (algunos son VIP y pagan el triple) y tres mejoras: precio, rapidez y estantería.
- **Personal**: cajeros que atienden por ti, encargados que ingresan la caja solos y hasta 6 cazadores contratados que cazan en la zona que elijas y llevan la mercancía a los negocios.
- **Armería**: mochila (hasta 70 piezas), botas, chaleco, perro de caza que muerde y sujeta a las presas, y 6 armas: arco, ballesta, escopeta (dispara en abanico), rifle, rifle de precisión y Rifle Dorado.
- **Pesca** en los embarcaderos del río.
- **Camión de reparto**: llega de vez en cuando con un pedido de carne, pieles o pescado y paga el doble.
- **Progresión**:
  - 25 misiones guiadas.
  - 3 encargos diarios, iguales para todos ese día.
  - Regalo diario con racha.
  - 20 logros.
  - Ganancias mientras el juego está cerrado (hasta 4 horas), con la pantalla «Mientras no estabas…».
- **Sorpresas para que no se haga pesado**:
  - Animales dorados (7 %): brillan, dejan el triple de piezas y un montón de monedas.
  - Rachas: cazar seguido da «¡Doble!», «¡Triple!», «¡Imparable!»… con monedas extra que crecen con la racha.
  - Disparos críticos (12 %): más del doble de daño, con número grande.
  - Cofres del tesoro que aparecen por las zonas abiertas cada minuto o dos.
  - Hora punta en el pueblo cada pocos minutos: 45 s con el doble de clientes, que pagan +50 %.
- **Día y noche**: por la noche se encienden las farolas, aparecen luciérnagas y los lobos ven más lejos.
- **Creador de personaje**: hombre o mujer, piel, pelo, ropa y sombrero.
- **Ajustes**:
  - Sonido (efectos sintetizados, sin archivos).
  - Vibración.
  - Calidad gráfica: Alta (120 Hz, sombras finas y brillo), Equilibrada o Ahorro.
  - Apariencia: automática, clara u oscura.

## Proyecto
- `Coto/Game/`: el mundo 3D con SceneKit.
  - Personas y animales son modelos 3D profesionales con esqueleto y animaciones (andar, correr, apuntar, disparar, pastar, galopar, atacar, morir…), de los packs gratuitos CC0 de [Quaternius](https://quaternius.com) (licencia en `tools/MODELS-LICENSE.txt`). Los árboles, las armas y la comida también son suyos.
  - `tools/rigconvert.py` convierte los glTF a un formato binario propio (`.rig`/`.anim`, ~13 MB en total): animaciones remuestreadas a 30 fps, puntos de anclaje para el arma, la mochila y el sombrero, y piel y pelo teñibles.
  - En el juego, `RigAnimator` (en CotoKit, probado) mezcla las animaciones con fundidos y `SCNSkinner` deforma la malla. La geometría se comparte entre copias y los personajes lejanos se animan menos a menudo.
  - Personas con textura pintada a mano (Universal Base Characters con los trajes de guardabosques y campesino del kit
    Modular Character Outfits, pelo, barba y cejas), animadas con la Universal Animation Library: el cazador y sus ayudantes
    van de guardabosques; clientes, cocineros y cajeros de campesinos. La piel se oscurece y el pelo toma el color elegido
    multiplicando su pintura. Todo CC0 de Quaternius, unido por `tools/build_world.py` sobre un mismo esqueleto.
  - Accesorios del Fantasy Props MegaKit: barriles (con manzanas), cajas, cubos, bancos, carros de mercado, el armero de
    la armería y la mesa con monedas de la oficina.
  - Naturaleza y pueblo de los MegaKits CC0 de Quaternius (Stylized Nature y Medieval Village), montados por `tools/build_world.py`:
    - Árboles, hierba, flores, helechos, arbustos, setas y rocas, con texturas pintadas a mano; cada zona tiene su propia vegetación densa, repartida en parcelas para que solo se dibuje lo que se ve.
    - Casas de entramado, ladrillo y piedra hechas con las piezas modulares del kit (paredes, ventanas con contraventanas, puertas, tejados de teja, chimeneas), con mapas de relieve. La armería y la oficina también son casas del kit; las ventanas se encienden de noche.
    - La plaza está empedrada con la textura del kit, también con relieve.
  - El río fluye: las ondas del agua se desplazan corriente abajo.
  - Texturas pintadas a mano por `tools/paint_textures.py` (hierba, adoquines, asfalto, tablas, tejas, piedra y paja), que se repiten sin costuras y se tiñen con el color de cada material.
  - Acabado de juego móvil: luz cálida de borde en personajes y animales, sombra de contacto bajo cada uno, sombras tintadas de azul, oclusión ambiental y gradación de color (en calidad Alta).
  - Terreno de una pieza con colores por vértice, partículas y luz física. La interfaz (marcador, paneles y creador) está hecha en SwiftUI con Liquid Glass.
- `CotoKit/`: toda la lógica, solo con Foundation: economía, negocios y colas, zonas, animales, mejoras, misiones, encargos, camión y ganancias sin conexión.
- Tests:
  - 28 tests con Swift Testing (lógica y carga y animación de todos los modelos 3D).
  - 6 recorridos de interfaz con capturas: primer arranque y paseo, caza, pueblo y paneles, río, jefe y nieve.

Todo se guarda solo en el iPhone, sin cuentas ni anuncios.

## Tienda de monedas

Toca el contador de monedas (arriba a la izquierda) para abrir la tienda: seis packs, de «Bolsillo» (0,99 €) a «Mina de oro» (49,99 €), que dan más monedas cuantas más zonas tengas abiertas. Está hecha con StoreKit 2 pero **desactivada** (`Shop.purchasesEnabled = false` en `CotoKit/Shop.swift`): por ahora comprar solo avisa de que llegará pronto. Para activarla hace falta publicar en la App Store, crear los productos consumibles `coto.coins.*` en App Store Connect y poner la bandera a `true`.
