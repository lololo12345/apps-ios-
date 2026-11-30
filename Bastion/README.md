# Bastión: el valle salvaje

Juego de aventura y construcción en 3D para iPhone, en horizontal y a 120 Hz. Creas tu personaje, recoges madera,
bayas, piedra y setas, pescas y cazas, vendes en el mercado, levantas un pueblo con aldeanos que trabajan para ti,
construyes puentes para cruzar el río y defiendes la hoguera de los bandidos cada noche.

| | |
|---|---|
| ![Título](docs/screenshots/01-title.jpg) | ![Creador de personaje](docs/screenshots/02-creator.jpg) |
| ![Pueblo](docs/screenshots/06-village.jpg) | ![Aldea](docs/screenshots/09-aldea.jpg) |
| ![Pesca](docs/screenshots/15-fishing.jpg) | ![Puente](docs/screenshots/18-bridge.jpg) |
| ![Noche](docs/screenshots/20-night.jpg) | ![Oso Pardo](docs/screenshots/21-boss.jpg) |

## Qué incluye
- **Mundo 3D (SceneKit)**: valle con relieve, ríos hundidos con agua animada, colinas en el horizonte, materiales
  físicos, sombras del sol, ciclo de día, atardecer y noche, hoguera, antorchas y ventanas iluminadas, humo, brasas,
  luciérnagas y hojas que caen.
- **Personaje de verdad**: hombre o mujer, piel, peinado, color de pelo y ropa (cambiable en Ajustes). Brazos y piernas
  animados al andar y al usar hacha, pico, hoz, espada o caña.
- **Aldea**: cabañas, aldeanos que contratas y a los que das trabajo (leñador, recolector, cantero, pescador); se les
  ve trabajar y producen también con el juego cerrado (hasta 8 horas).
- **Economía**: mercado con precios diarios y producto estrella, taller con recetas (tablas, ladrillos, tartas, guisos,
  pescado a la brasa, asados), encargos de vecinos, regalo diario con racha, 17 misiones y 14 logros.
- **Pesca** con minijuego en la orilla y **caza**: los lobos dan piel y los jabalíes carne.
- **Noches**: bandidos y lobos atacan la hoguera; torres con arqueros y empalizada para defenderla.
- **Jefe**: el Oso Pardo guarda el segundo río; avisa antes de embestir y llama a los lobos a media vida.
- Joystick flotante, golpe fuerte, pellizco para acercar la cámara.

## Proyecto
- `BastionKit/`: reglas del juego (economía, aldeanos, pesca, combate, misiones), probadas con Swift Testing.
- `Bastion/Game/`: mundo 3D (`World3D`, `Terrain3D`, `Props3D`, `Rigs3D`, `Look3D`), pantallas y paneles.
- UI tests: primer arranque con creador y un test que arrastra el joystick y comprueba que el personaje anda; aldea,
  pesca, puente, noche y jefe. En `-uiTesting` el mundo se dibuja más ligero (el simulador de la CI no tiene GPU).
