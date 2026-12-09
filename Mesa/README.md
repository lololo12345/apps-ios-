# Mesa

Modo escritorio con Liquid Glass: conecta el iPhone a un monitor (cable USB-C/HDMI o AirPlay) y trabaja con
ventanas, Dock, barra de menús y el propio iPhone como trackpad y teclado. Sin monitor, el escritorio se puede
probar en el iPhone en horizontal.

**En el monitor** (capturas de la vista previa en el simulador; en un monitor se ve igual, a más tamaño)

| Escritorio | Trabajo a media pantalla | Apps en cuartos |
|---|---|---|
| ![](docs/screenshots/01-escritorio.jpg) | ![](docs/screenshots/02-trabajo.jpg) | ![](docs/screenshots/03-apps.jpg) |
| **Juegos en tercios** | **Terminal, monitor y pizarra** | **Todas las apps** |
| ![](docs/screenshots/04b-buscaminas.jpg) | ![](docs/screenshots/06-herramientas.jpg) | ![](docs/screenshots/07-lanzador.jpg) |
| **Mission Control** | **Centro de control** | **Presentaciones** |
| ![](docs/screenshots/08-mission-control.jpg) | ![](docs/screenshots/09-centro-de-control.jpg) | ![](docs/screenshots/12-presentaciones.jpg) |
| **Archivos y Fotos** | **Tema claro** | **Ajustes → Cristal** |
| ![](docs/screenshots/13-archivos-fotos.jpg) | ![](docs/screenshots/17-escritorio-claro.jpg) | ![](docs/screenshots/15f-cristal-invisible.jpg) |
| **Ajustes → Iconos** | **Menús como en macOS** | |
| ![](docs/screenshots/15e-ajustes-iconos.jpg) | ![](docs/screenshots/16-menu.jpg) | |

**En el iPhone**

| Inicio | Trackpad | Mando: presentar | Ajustes |
|---|---|---|---|
| ![](docs/screenshots/20-inicio.jpg) | ![](docs/screenshots/21-trackpad.jpg) | ![](docs/screenshots/24-mando-presentar.jpg) | ![](docs/screenshots/25-ajustes.jpg) |

## Qué incluye

**Escritorio (en el monitor)**
- Fondos dinámicos que cambian con la hora, o 8 fondos fijos; tema oscuro o claro.
- Barra de menús con los menús de cada app, batería, red, centro de control, búsqueda y reloj.
- Dock con «Todas las apps», ampliación al pasar el puntero, puntos de apps abiertas, ventanas minimizadas,
  papelera, ocultación automática y posición abajo, a la izquierda o a la derecha.
- Iconos y carpetas en el escritorio: seleccionar (también con recuadro), arrastrar, renombrar, papelera.
- Widgets: reloj, calendario, tiempo, batería, música, nota rápida, recordatorios y reloj mundial.
- Lanzador de apps, buscador (apps, notas, cálculos, webs), centro de notificaciones y avisos.
- Varios escritorios y Mission Control, salvapantallas y bloqueo, y al volver se reabren las ventanas.

**Ventanas**
- Mover, cambiar de tamaño, minimizar, maximizar y pantalla completa.
- Encajar en mitades, cuartos y tercios (arrastrando al borde o desde el menú), organizar todas las ventanas,
  ⌘Tab y menús contextuales.

**El iPhone como mando**
- Trackpad: un dedo mueve el puntero, tocar hace clic, mantener y mover arrastra, dos dedos desplazan
  (tocar con dos dedos es clic derecho) y deslizar con tres dedos abre Mission Control o cambia de escritorio.
  Con vibración.
- Teclado del iPhone (con su dictado) y fila de atajos; con un teclado físico funcionan los atajos ⌘.
- Mando: música y vídeo, presentaciones con notas y la siguiente diapositiva, y una pizarra para dibujar con el
  dedo en la pantalla grande.

**19 apps**: Navegador (pestañas, marcadores, historial, descargas), Notas, Archivos, Fotos, Vídeo, Música,
Calculadora (básica y científica), Calendario, Recordatorios, Reloj (mundial, cronómetro, temporizador, Pomodoro),
Tiempo, Terminal, Pizarra, Presentaciones, Monitor del sistema, Buscaminas, 2048, Solitario y Ajustes.

## Límites
- iOS no deja abrir otras apps de iPhone dentro de las ventanas: las apps son las de Mesa.
- No se usa un ratón Bluetooth; el puntero se mueve con el trackpad del iPhone.
- Probado en el simulador (CI) con la vista previa del escritorio. El simulador no tiene monitor externo, así
  que la escena del monitor no se ha probado en un iPhone real.

## Proyecto
- `Mesa/Desk`: estado del escritorio, puntero, entrada y servicios (batería, red, fotos, calendario, música).
- `Mesa/Desktop`: lo que se ve en el monitor (ventanas, Dock, barra, superposiciones, widgets).
- `Mesa/Apps`: las apps del escritorio. `Mesa/Phone`: las pestañas del iPhone.
- `MesaKit/`: lógica sin interfaz (ventanas y encaje, atajos, calculadora, terminal, juegos, calendario) con
  tests de Swift Testing; los tests de interfaz sacan las capturas.

Todo se guarda solo en el iPhone.
