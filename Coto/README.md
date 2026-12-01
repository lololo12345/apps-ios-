# Coto Dorado

Juego 3D en vertical de caza y negocios. Cazas animales, la carne se apila en tu espalda, la llevas a tus negocios, atiendes la cola de clientes y con el dinero desbloqueas zonas, mejoras y ayudantes.

<!-- screenshots -->

## Cómo se juega
- **Muévete** arrastrando el dedo por cualquier parte de la pantalla; el joystick aparece bajo el pulgar. Pellizca para acercar o alejar la cámara.
- **Caza sola**: disparas automáticamente al animal más cercano que esté a tiro. La carne y las pieles saltan a la mochila de la espalda, donde se apilan y se balancean al andar.
- **Vende**: ponte detrás del mostrador de un negocio. Descargas la mercancía en la mesa, el cocinero la prepara y los clientes de la cola la compran. Los billetes se van apilando junto a la caja y vuelan hacia ti.
- **Compra pisando carteles**: el dinero va saliendo poco a poco hacia el cartel de una verja (zona nueva) o de una obra (negocio nuevo).
- Una **flecha dorada** en el suelo te indica siempre adónde ir: la misión actual o, con la mochila llena, el negocio donde descargar.

## Qué incluye
- **6 zonas**: Pradera, Bosque, Río, Sabana, Montaña y Nieve, cada una con su terreno, vegetación y clima (hojas, motas de polvo, nieve).
- **11 animales con su propio comportamiento**: conejo, ciervo, jabalí, lobo, pato, antílope, búfalo, cabra montés, alce, reno y oso.
  - Unos pastan y huyen.
  - Otros atacan, como el lobo, el jabalí o el oso.
  - Otros embisten si les disparas, como el búfalo y el alce.
- **3 jefes** con barra de vida y embestida anunciada: el Oso Gigante, el Búfalo de Hierro y el Alce Dorado.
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
- **Día y noche**: por la noche se encienden las farolas, aparecen luciérnagas y los lobos ven más lejos.
- **Creador de personaje**: cuerpo, piel, pelo, peinado, ropa, sombrero y barba.
- **Ajustes**:
  - Sonido (efectos sintetizados, sin archivos).
  - Vibración.
  - Calidad gráfica: Alta (120 Hz, sombras finas y brillo), Equilibrada o Ahorro.
  - Apariencia: automática, clara u oscura.

## Proyecto
- `Coto/Game/`: el mundo 3D con SceneKit.
  - Terreno de una pieza con colores por vértice.
  - Personas y animales articulados, construidos a partir de un esqueleto paramétrico.
  - Partículas y luz física.
  - La interfaz (marcador, paneles y creador) está hecha en SwiftUI con Liquid Glass.
- `CotoKit/`: toda la lógica, solo con Foundation: economía, negocios y colas, zonas, animales, mejoras, misiones, encargos, camión y ganancias sin conexión.
- Tests:
  - 22 tests de lógica con Swift Testing.
  - 6 recorridos de interfaz con capturas: primer arranque y paseo, caza, pueblo y paneles, río, jefe y nieve.

Todo se guarda solo en el iPhone, sin cuentas ni anuncios.
