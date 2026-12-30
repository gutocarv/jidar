# jidar

[🇧🇷 Português](README.md) · [🇬🇧 English](README.en.md) · **🇪🇸 Español**

**Mapa en tiempo real de los territorios acústicos de las aves.**
Un detector de especies (BirdNET) dice *quién* canta; un micrófono de 4 canales (ReSpeaker) dice *desde dónde*. jidar cruza ambos datos y dibuja cada canto en un mapa polar alrededor de la casa, orientado al Norte.

🗺️ **Mapa en vivo (estación Serra do Japi, Brasil):** https://gutocarv.github.io/jidar/

🎼 **Ornitotrópio, Concerto para Vireo & Reich:** los mismos cantos en forma de música, cada ave una voz (usa audífonos): https://gutocarv.github.io/jidar/ornitotropio.html

---

## Qué hace

- Registra la dirección de llegada del sonido (DOA) una vez por segundo.
- Cruza cada detección de especie con la dirección medida en el mismo instante (ventana de ±3 s).
- Lo muestra en un panel local en tiempo real (red de la casa) y publica un mapa público actualizado cada 15 min, sin servidor: la Pi escribe un `data.json` en GitHub y GitHub Pages sirve la página.

**El mapa público** (`index.html`, un solo archivo, sin compilación):

- filtro de especies **aditivo** (búsqueda, "más activas", grupos taxonómicos);
- **ventana de tiempo** arrastrable en una línea de tiempo, por período o "misma hora, todos los días";
- zoom y desplazamiento (rueda, arrastre, pellizco en el móvil), barra de escala;
- colores por grupo taxonómico; panel lateral con foto (Wikipedia);
- ventana de presentación en PT, EN y ES.

## Cómo funciona

```
detector (BirdSuite / BirdNET-Pi) → birds.db ──┐
ReSpeaker → doa_logger.py → doa_log.csv ───────┤
                                               ▼
                       correlate.py (cron, 5 min) → detections_com_azimute.csv
                                               │
              ┌────────────────────────────────┴───────────────┐
              ▼                                                ▼
 dashboard_server.py (WebSocket) → dashboard.html      export_json.py (cron, 15 min)
        panel local, tiempo real                        → data.json en GitHub → Pages → index.html
```

`rotation_offset` (la calibración del Norte) se aplica **una sola vez**, en `correlate.py`; el registro bruto del micrófono nunca se modifica.

## Requisitos

- Raspberry Pi 4 o 5 (**ventilador activo**: sin él llegó a 82 °C y perdió la red), Raspberry Pi OS con Python 3.11+.
- Un detector que escriba en un `birds.db` SQLite: [BirdSuite](https://github.com/EvaldoOliveira/BirdSuite) (Evaldo Oliveira) o BirdNET-Pi.
- [ReSpeaker USB 4-Mic Array](https://wiki.seeedstudio.com/ReSpeaker-USB-Mic-Array/) (USB `2886:0018`).
- Una cuenta de GitHub (para el mapa público; opcional).

## Instalación (en la Pi)

```bash
git clone https://github.com/TU_USUARIO/jidar.git
cd jidar/station
bash install.sh          # como usuario normal, SIN sudo delante
```

¿Sin git en la Pi? Ejecuta `bash tools/make-kit.sh` en tu computadora para generar `jidar-kit.tar.gz`; cópialo con `scp`, `tar xzf` y ejecuta `install.sh` dentro de la carpeta.

El instalador es idempotente: instala dependencias, el driver del ReSpeaker (con el arreglo para Python 3.11+), la regla udev, el modo WAL de la base de datos, tres servicios systemd (`jidar-doa`, `jidar-server`, `jidar-web`) y dos crons. Nunca sobrescribe un `config.json` existente.

Si tu base de datos no está en `~/BirdSuite/config/data/birds.db`, ejecuta `BIRDNET_DB=/ruta/birds.db bash install.sh` y ajusta `db_path` en `config.json`.

### 1. Calibrar el Norte

El ReSpeaker no sabe dónde está el Norte; se lo dices una vez.

1. Reproduce un canto conocido en un altavoz ubicado **exactamente al Sur** del micrófono, en línea recta, con volumen alto y sin otras fuentes fuertes.
2. Ejecuta `python3 correlate.py` y lee el azimut asignado a esas detecciones:
   `awk -F, '$1 ~ /HH:MM/ && $4 == "NOMBRE" {print $1, $6}' detections_com_azimute.csv`
3. `rotation_offset = 180 − azimut_leído`. Ponlo en `config.json` y ejecuta `correlate.py` otra vez: debe salir ~180°.
4. Verifica desde el Este (debe salir ~90°). Si mueves o giras el micrófono, repite.

### 2. Publicar el mapa (opcional)

1. Haz un *fork* de este repositorio y activa **Settings → Pages → Deploy from branch → main / (root)**.
2. Crea un token *fine-grained*: solo tu repositorio, **Contents: Read and write** + Metadata: Read-only.
3. En la Pi: `nano ~/usb_4_mic_array/config.json` y completa `github.token` y `github.repo` (`tu_usuario/jidar`). **Pega el token solo ahí**: nunca en un chat, correo o commit.
4. Ejecuta `bash install.sh` otra vez: programa la exportación (`export_json.py`, cada 15 min).
5. En ~2 min el mapa aparece en `https://TU_USUARIO.github.io/jidar/`.

> ⚠️ **Privacidad.** El `data.json` publicado contiene especies, horas y direcciones, además de las dimensiones de la casa; **no** contiene coordenadas. Aun así, el conjunto de detecciones revela rutinas y dónde está, más o menos, la estación. Decide si eso puede ser público.

## Estructura del repositorio

| Ruta | Contenido |
|---|---|
| `index.html` | Mapa público (página única, lee `data.json`). |
| `data.json` | Lo escribe la estación. **No lo edites.** |
| `station/` | Todo lo que corre en la Pi: `install.sh`, `doa_logger.py`, `correlate.py`, `dashboard_server.py`, `dashboard.html`, `export_json.py`, `config.example.json`. |
| `docs/` | Notas de campo (problemas reales y soluciones), en PT y EN. |
| `tools/make-kit.sh` | Empaqueta `station/` en `jidar-kit.tar.gz`. |

## Formato de `data.json`

Igual que en [`README.en.md`](README.en.md#datajson-format). Los nombres de los campos están en portugués por razones históricas (`azimute`, `qualidade`, `quadrante`). `qualidade`: `ok`, `azimute_disperso`, `baixa_atividade` o `sem_dados`; el mapa dibuja solo `ok`.

`house`: por herencia de nombres, `width_m` es la dimensión en el eje **Norte–Sur** y `height_m` en el eje **Este–Oeste** (hoy 12 y 9).

## Limitaciones conocidas

- Dirección, no posición: un punto significa "vino de esa dirección", no "estaba a X metros". La distancia exige dos o más estaciones.
- Los reflejos en las paredes sesgan el azimut dentro de casa; el micrófono debe estar al aire libre.
- El offset vale solo para la posición y orientación en que se calibró.

Más detalles en las notas de campo: [`docs/FIELD_NOTES.md`](docs/FIELD_NOTES.md) (EN) · [`docs/NOTAS_DE_CAMPO.md`](docs/NOTAS_DE_CAMPO.md) (PT).

## Hoja de ruta

Micrófono exterior (extensión USB activa de 4 m, caja IP67) · segundo ReSpeaker para altitud · varias estaciones en un mismo mapa · mapa de calor angular.

## Preguntas abiertas (sugerencias de issues)

Preguntas que el proyecto aún no sabe responder. Cada punto puede convertirse en un issue (plantillas listas; véase [CONTRIBUTING.md](CONTRIBUTING.md)); las dudas y contribuciones son bienvenidas. Los números provienen de un análisis preliminar (diciembre de 2026, pocos días de datos) y valen como indicio, no como resultado.

1. **¿El azimut pertenece al ave más fuerte del momento?** En ~69% de las detecciones `ok` hay otra especie dentro de ±3 s, y en ~98% de esos pares el azimut es prácticamente el mismo (≤3°). Hipótesis: el DOA sigue a la fuente dominante, y las especies de canto débil heredan la dirección de la más fuerte. Prueba: dos fuentes simultáneas con volúmenes relativos variados.
2. **¿El audio procesado del chip favorece a la fuente más fuerte?** El canal 0 del ReSpeaker pasa por cancelación de eco, supresión de ruido, control de ganancia y detección de voz, pensados para el habla. Comparar con los canales brutos 1–4 y probar los parámetros de `tuning.py` con el mismo playback.
3. **Dirección por banda de frecuencia.** Grabar recortes de los 4 canales brutos por detección y calcular la dirección solo en la banda de cada especie, para separar voces simultáneas.
4. **Micrófono al aire libre.** Recalibrar el Norte y comprobar el Este (90°). Criterios de éxito: paso mediano entre cantos por debajo de ~15°; desviación del azimut oscilando entre 1 y 3° en vez de 0; los ángulos que se repiten entre bouts dejan de aparecer.
5. **Segundo array.** Alejado del primero: triangulación (posición). Junto a él, con el plano vertical: altura. Los dos aparatos tienen el mismo ID USB y ningún número de serie, así que hay que identificarlos por el puerto físico.
6. **Marca "solo" × "en coro".** Marcar en el mapa las detecciones con otra especie dentro de ±3 s, para mostrar qué direcciones son más fiables.
7. **Trayectoria por especie (película).** Límite de bout por especie, modo "perchas" para quienes cantan en ráfagas, y la comparación entre un ave saltando de rama en rama, dos aves y artefacto.
8. **Experimentos controlados.** Protocolo de playbacks (posiciones medidas, dos fuentes, reflejos, A/B de parámetros) con registro de cada experimento y sus ventanas fuera del mapa; preferir sonidos no biológicos.
9. **Otros micrófonos.** Micrófonos sueltos y espaciados piden un reloj común (una única interfaz multicanal); evaluar costo y sincronización.
10. **Indicadores de salud del hardware.** Recalcular tras cada cambio: fracción de detecciones con otra especie dentro de ±3 s en el mismo azimut, fracción de cantos con desviación 0, paso mediano y solapamiento de las distribuciones de azimut entre días en el mismo horario.

## Créditos

[BirdNET](https://birdnet.cornell.edu/) (Cornell Lab of Ornithology / TU Chemnitz) · BirdNET-Pi · [BirdSuite](https://github.com/EvaldoOliveira/BirdSuite) (Evaldo Oliveira; base de datos y detección de especies) · [Seeed/ReSpeaker `usb_4_mic_array`](https://github.com/respeaker/usb_4_mic_array) (driver DOA) · miniaturas de Wikipedia.

## Licencia

MIT. Ver [`LICENSE`](LICENSE). Un proyecto de **Guto Carvalho**, Serra do Japi, Brasil.
