# Bitácora — bitacora-project

Registro de decisiones de este repositorio. Lo más reciente arriba.
Se lee sola al empezar sesión; hay que anotar antes de terminar y **hacer commit**,
que es lo que la lleva a los demás dispositivos.

Aquí van decisiones **de producto**. La infraestructura de quien lo usa va a su propio
registro privado — ver el aviso del README.

Formato: `## AAAA-MM-DD — [dispositivo] titular`

---

## 2026-12-21 — [PC viejo] Tarifas de Opus 5.6 y Sonnet 5.6

Un modelo sin tarifa deja callado el punto de corte, así que las sesiones en 5.6 se quedaban sin aviso. Añadidos los dos
en `coste-sesiones.py` (mismos precios que los 5.5, página de precios del 21-dic) y en `OTROS` de `punto-corte.py`.
Opus 5.6 no va en `TARIFAS_RAPIDO`: en la API de primera parte no tiene modo rápido.

## 2026-11-30 — [PC viejo] El aviso de contexto contaba «turnos» en otra unidad que el punto de corte

**Visto en una sesión del PC viejo:** el aviso decía 186 turnos y `punto-corte.py` contaba 70.
`hooks/userpromptsubmit-contexto.sh` hacía `grep -c '"type":"assistant"'`, que cuenta LÍNEAS, y
Claude Code parte cada respuesta en una línea por bloque (pensamiento, texto, cada tool_use) con el
mismo id. El agente comparaba «turnos que quedan» contra el punto de corte con dos unidades.

- **Ahora:** ids `msg_` únicos en líneas assistant, sin las de uso a cero; la misma unidad que
  `contextos()` de `punto-corte.py` (que descarta sintéticos, que llevan uuid, y uso a cero). Sigue
  sin jq ni node.
- **Test:** sección nueva en `scripts/probar-hooks-rapidos.sh` (2 respuestas en 5 líneas, un
  sintético y una de uso cero; cruza el número del aviso con el de `contextos()`). Rojo primero
  (5 y luego 3 frente a 2), verde ahora: 27/27.
- **Comprobado en real:** la línea literal del hook frente a `contextos()` en los 320 transcripts
  del PC viejo, 0 diferencias (con solo el filtro de ids quedaban 3, una de 68 frente a 136, por las
  respuestas con uso a cero). El hook instalado, de punta a punta en una sesión de 343k: JSON
  válido, 173 turnos (con el conteo viejo, 391).
- **Auditor:** pasa con reparos. Arreglado: la sintética del test no tenía el formato real y el
  filtro `msg_` no lo probaba nadie (comprobado con un mutante sin ese filtro: rojo). Anotado en
  el hook: el filtro de cero y `ultima_usage` dependen del orden de claves de `usage`; si Claude
  Code lo cambia, el aviso se calla sin error y el banco no lo ve.
- **Instalación:** en el PC viejo `~/.claude/settings.json` llama al hook directamente desde este
  repo, sin copia, así que ya está activo. En el PC Nuevo debería bastar con `git pull` si su
  `settings.json` apunta igual (sin comprobar desde aquí).

## 2026-11-30 — [PC viejo] El punto de corte salía mal por dos sitios: arranque inflado y tarifas de otro modelo

**Visto en una sesión real:** con 381k de contexto el script daba «cortar solo compensa a partir de
58 turnos» y 0,08 $ por turno.

- **Arranque:** era el contexto en la respuesta 15, y esa sesión ya estaba implementando (98k al
  empezar, 283k en la 15). Ahora es `min(respuesta 15, 1,5 × respuesta 1)` y el texto dice cuándo ha
  actuado el tope. Medido en 236 sesiones del PC viejo: respuesta 1, mediana 89k; respuesta 15, 128k;
  proporción mediana 1,45. Descartado «contexto justo antes de la primera escritura»: en esa sesión
  daba 214k.
- **Tarifas, el fallo gordo:** `TARIFAS` no tenía los modelos 5.5 ni 5.2 y `tarifa_de` cogía el
  prefijo, así que Sonnet 5.5 cobraba la lectura de caché al doble (0,20 en vez de 0,10), Opus 5.5 y
  Fable 5.2 con precios del anterior, y Haiku 5.5 se quedaba sin tarifa. **Todo coste y punto de corte
  de esos modelos anterior a hoy está mal.** Ahora un modelo que no está en la tabla no tiene tarifa
  (solo se admite sufijo de fecha). Haiku 5.5 tiene dos precios según el prompt pase de 100k
  (`TARIFAS_PROMPT_LARGO`). Fuente: la página de precios de Anthropic, leída hoy.
- Los «otros modelos» del aviso son los 5.5; las respuestas sintéticas a cero no cuentan; en `/fast`
  los euros salen con la tarifa rápida.
- Con la sesión de arriba a 460k: 0,05 $ por turno y corte a partir de 19 turnos.
- `probar-coste-auditor.sh` llevaba en rojo el caso 15 desde `8fc1b96` (el arranque dejó de llamar al
  auditor): ya no exige la marca a ese hook.
- **Pruebas:** banco nuevo `python scripts/probar-punto-corte.py` (13). `probar-hooks-rapidos.sh`
  25/25, `probar-coste-auditor.sh` 15/15. `auditor`: pasa; su único hallazgo (el `/fast`), aplicado.
- **Para la otra máquina:** nada; el hook lee los scripts del repo y el arranque lo actualiza solo.

---

## 2026-11-23 — [PC Nuevo] Sección 1e del arranque: corre los dos `--comprobar` de flota y avisa si fallan

**Por qué:** el 23-nov `config/LIZAR.md` llevaba 4 días pasado de su tope de tamaño y el
`AGENTS.md` de Codex desfasado, y nadie lo vio. Los dos scripts existían y se corrían a mano.

**Qué hace** (`hooks/sessionstart-leer.sh`, entre la 1d y la 2): ejecuta
`estado-lizar.sh --comprobar` y `generar-agents-codex.sh --comprobar`, con timeout y dentro del
presupuesto de tiempo. **Calla solo si el script sale con 0 Y dice «AL DÍA»**. Si no, abre un
aviso `=== NO PASA: … ===` (el script dice que no: salida 1-123, con sus palabras, hasta 6
líneas) o `=== NO SE PUDO COMPROBAR: … ===` (script ausente, 126/127, 124 de timeout, señal, o
salida 0 sin «AL DÍA»), más la orden que lo arregla y la que repite la comprobación. Sin tiempo
de presupuesto, lo dice en `saltado()`.

**Decisiones:**
- Los scripts se buscan **junto al CLAUDE.md canónico** de la 1d (`<repo>/scripts/`). Cero
  variables de configuración nuevas: no hay nada que añadir a las dos `bitacora.conf` ni que
  el comparador 2c tenga que avisar. Sin canónico configurado, la sección calla como la 1d.
- **Codex se salta sin avisar si no existe la carpeta de su `AGENTS.md`** (máquina sin Codex:
  el PC viejo). Ahí el aviso sería permanente y sin arreglo posible, y un aviso que no se
  puede atender entrena a ignorarlos todos.
- Acoplamiento asumido: depende del literal «AL DÍA» que imprimen los dos scripts. Si alguien
  lo cambia, el hook avisa «no dijo AL DÍA» (falla ruidoso, no callado).

**Prueba:** `scripts/probar-1e-comprobaciones.sh` (43 casos, ~1 min en Git Bash): copia temporal
de flota con los scripts reales, rotos de uno en uno (LIZAR.md pasado de tope, bloque económico
caducado, falta el import, AGENTS.md editado a mano o ausente, script ausente / vaciado / 127 /
colgado, delimitador del sobre en la salida, 500 líneas de salida, sin presupuesto) y el hook
entero con HOME falso. **Se mutó el hook ocho veces** (quitar el «AL DÍA», dejar pasar 124,
quitar el saneado, quitar el recorte, apagar Codex, ignorar salida 1, borrar el `case` de las
pistas, cruzar las pistas 1 y 2) y el banco cazó las ocho.
`probar-1d-deriva.sh` acotaba su bloque hasta «2.»: ahora hasta «1e|2», o habría extraído la 1e.
Coste medido de los dos scripts: ~1,5 s por arranque en esta máquina.

**Revisión (`silent-failure-hunter` + `auditor`), lo que salió y qué se hizo:**
- **Real y grave, arreglado:** el hook salía con 0 bytes si `SALIDA` estaba vacía aunque `DEGRADADO`
  no (la 1e sin presupuesto de tiempo se leía como arranque limpio; la 1d igual). Ahora
  `[ -z "$SALIDA" ] && [ -z "$DEGRADADO" ] && exit 0`. Casos 15a/15b, en rojo antes del arreglo.
- `CODEX_AGENTS_MD` definida en la conf (sin `export`) hacía que el título nombrara un fichero y el
  script comprobara otro: ahora se pasa explícita al hijo (caso 16, rojo antes). Además `timeout -k 2`
  y pista propia para la salida 3 de `estado-lizar.sh`.
- El banco no probaba qué pista se elige y dependía del `LIZAR.md` vivo (239 líneas + 60 > 280):
  ahora una aserción por pista con texto exclusivo, y el caso 2 añade 400 líneas.
- El caso 12 era vacuo (`${CANON:-…}` trata «vacío» como «sin definir»): ahora `${CANON-…}`.
- **Decisión abierta, NO tocada:** la 1e es la única sección con nombres de LIZAR en un hook que
  se declara sin nada de ninguna organización. Alternativa: una lista de comprobadores en la conf
  (habría que ponerla en las dos `bitacora.conf`). Se queda como está por ser repo de uso propio;
  la cabecera de la sección lo dice.
- **Límites conocidos:** según `LIZAR.md` §2 Codex solo está en el PC Nuevo (no comprobado en el PC viejo), así que allí esa comprobación no corre si falta `~/.codex` (si se
  borra `~/.codex` en el PC Nuevo, se apaga sin rastro). El bloque económico caduca el 5-dic-2026
  (marca del 5-nov + 30 días) y desde entonces avisará en cada arranque hasta regenerarlo.

---

## 2026-11-07 — [PC viejo] Los dos hooks lentos: no era el ssh. Caché en el arranque y cálculo en segundo plano en el aviso de contexto

**Medido, no supuesto** (traza con `PS4` y `$EPOCHREALTIME` sobre el hook real, PC viejo):

- **`sessionstart-leer.sh`, 19 s:** la sección **2c local se comía 10 s**: un `grep -r` por cada
  clave que falta en la conf y otro por cada variable del código, ~70 procesos a ~0,1 s en Git
  Bash. El `ssh` del índice: **1 s**. El `fetch` del repo: 1,7 s. El resto, procesos sueltos.
- **`userpromptsubmit-contexto.sh`:** en el día a día tarda 0,7-1 s. Lo caro era el disparo de los
  200k/400k: dos Python **con `timeout 10` cada uno dentro de un hook con plazo de 10 s**, y la
  marca de «ya avisado» escrita ANTES. Los transcripts registran 5 cortes (`hook_cancelled`,
  13-35 s); **3 dejaron la marca puesta: tres sesiones que cruzaron los 200k sin aviso.**

**Qué se ha hecho:**

- **2c cacheada** en `~/.claude/bitacora-cache-2c`. Clave: md5 de fecha, tamaño y ruta de la conf,
  el `.example` y todo `hooks/ scripts/ servidor/` (un `git pull`, un fichero borrado o tocar la
  conf la invalidan). **Arranque: 14-16 s → 6-7 s**, salida idéntica byte a byte.
- **Aviso de contexto asíncrono:** los Python corren descolgados y dejan el resultado en
  `bitacora-contexto-visto.calculo/`. El hook espera hasta 8 s desde que arrancó; si no llega,
  sale sin marca y **el aviso sale en el mensaje siguiente**. Un turno tarde, nunca perdido. La
  marca se escribe justo antes del aviso. Cálculo muerto (>3 min) o carpeta sin escritura → aviso
  sin cifras. Resultado de >10 min (otro contexto, p. ej. tras compactar) → se recalcula.
- **Probado:** banco nuevo `scripts/probar-hooks-rapidos.sh` (25/25: rápido, Python de 9 s,
  muerto, viejo, sin escritura, bajo umbral, y la caché de 2c usada e invalidada). Lanzado desde
  Node como lo hace Claude Code: vuelve a los 7,5 s y el cálculo de fondo sobrevive. Y de punta a
  punta: **esta misma sesión cruzó los 200k y recibió el aviso con cifras** por el hook nuevo.
  Bancos previos: 2c 17/17, sobre 75/75, 1d 23/23, índice 37/37. Auditor: «pasa con reparos»,
  los tres reparos arreglados (resultado viejo, carpeta sin escritura, falta de banco).
- **Arreglado de paso:** el `\r` de Python en Windows invalidaba el JSON del aviso al leerlo de fichero.
- **Lo que queda:** `probar-sobre-arranque.sh` corre con el `$HOME` real y pisa la caché real; el
  arranque siguiente recalcula una vez (10 s). No es un fallo, solo un arranque lento tras el banco.
- **Para la otra máquina:** un `git pull` en `bitacora-project`; no hay claves nuevas en la conf.

## 2026-10-09 — [PC viejo] El arranque actualiza solo los clones limpios que van por detrás

El 9-oct el PC viejo tenía `lizar-clon` 47 commits atrás: el hook avisaba y no hacía nada.
Ahora la sección 0 de `hooks/sessionstart-leer.sh` clasifica cada PENDIENTE con
`sincronizar_clon()` y **solo** hace `fetch` + `merge --ff-only` si el clon está limpio
(en lo versionado) y va estrictamente por detrás. Sucio, divergido, adelantado, HEAD
desprendido, sin upstream o con un fichero local que el avance pisaría: no se toca y el aviso
dice por qué. Lo que sí actualiza lo cuenta siempre. Apagable con `BITACORA_AUTOPULL=no`.

- **Lo que halló la auditoría y se arregló:** git pisa en silencio un fichero IGNORADO (un
  `.env`) si el avance trae uno versionado con ese nombre → estado `PISARIA` antes del merge;
  el merge corre con timeout y `core.hooksPath=/dev/null` (un `post-merge` del clon era
  código ajeno en el arranque); reserva de 8 s para la sección 1; mismo criterio de «al día»
  que el clasificador (incluye la rama que dijo el servidor).
- **Pruebas:** `scripts/probar-autopull.sh` (21 casos, repos reales en temporal, incluye el
  `.env` ignorado, el hook post-merge y rutas con espacios) y, de punta a punta, el hook
  completo contra el servidor con `lizar-clon` clonado y atrasado 5 y 7 commits: lo dejó
  al día; con un fichero modificado no lo tocó. Los bancos de `indice-clon` y `1d-deriva` siguen en verde.
- **Para la otra máquina:** el hook viaja por git. Hace falta UN `git pull` en
  `bitacora-project` allí (el hook viejo no puede actualizarse a sí mismo); no requiere tocar
  su `bitacora.conf` (el default es `si`).
- **Sin medir:** timeout real de un fetch HTTPS colgado en Windows y si Git Credential Manager
  abre ventana con un token caducado (se pone `GCM_INTERACTIVE=never`, no se ha provocado).

## 2026-10-05 — [PC viejo] El aviso de contexto deja de recomendar cortar: da el punto de corte calculado

- **Por qué:** el aviso decía «es buen momento para cortar» y ordenaba «sugiérele cerrar» sin
  cuentas; las sesiones lo repetían. En `lizar-control` llevaba Oscar 16 chats. Medido ese día:
  abrir chat nuevo allí cuesta 1,62 $ (la sesión nueva relee bitácora y diseño), no los 0,50 $
  que se dijeron de memoria; cortar solo compensaba con más de 26 turnos pendientes.
- **Nuevo `scripts/punto-corte.py --sesion <id>`:** con las tarifas de `coste-sesiones.py` y el
  arranque medido en la propia sesión (contexto en su respuesta 15), da coste del turno aquí,
  coste de abrir chat nuevo (mismo modelo y otros) y **a partir de cuántos turnos pendientes
  compensa cortar**: N* = arranque × escritura_1h / ((contexto − arranque) × lectura).
- **`hooks/userpromptsubmit-contexto.sh`:** mismo disparo (200k y 400k), pero el texto ya no
  recomienda: trae ese cálculo y manda seguir sin mencionar el corte si queda menos trabajo que
  N*. Probado sobre la sesión real (284k, Opus 5.5 → N* = 26).
- La regla escrita va en el `CLAUDE.md` canónico (`bitacora-flota`), sección del corte.

---

## 2026-09-08 — [PC viejo] El .example documenta BITACORA_ESTADO_DUENO, que el código leía a escondidas

El chequeo 2c del hook de arranque avisaba en ESTA máquina de que
`BITACORA_ESTADO_DUENO` la lee el código (`scripts/sembrar-estado.sh:45`) y el
`.example` no la documenta. Era cierto y no era de la máquina: es del repo, así que
salía y va a seguir saliendo en todas hasta que se documente. Documentada, con el
porqué que ya estaba en el comentario del script: si `estado.txt` se queda de root, el
receptor de webhooks no puede reemplazarlo en el próximo push y el índice se congela en
la foto del sembrado sin que nadie se entere.

No cambia comportamiento: el valor documentado (`bitacora:bitacora`) es exactamente el
default del código, que es la condición para que el propio chequeo lo dé por bueno.

Comprobado ejecutando el hook de verdad (`source=startup` sobre este repo): la sección
«TU CONFIGURACION NO CUADRA» ya no sale. En la misma sesión se puso al día el
`~/.claude/bitacora.conf` del PC viejo, que arrastraba las cuatro claves de recorte
retiradas el 7-sep — pero eso es config local de máquina y no viaja por aquí.

## 2026-09-07 — [PC Nuevo] Los 18 casos que el repliegue dejó rotos: 17 eran obsoletos y uno no, y ese uno destapa una regresión del hook que sigue abierta

El repliegue de esta misma fecha (`8fc1b96`) reescribió el hook y no tocó
`scripts/probar-sobre-arranque.sh`, que se quedó en **46/64**. Ésta es la sesión propia que
pedía el apartado 8 de la entrada de la sección 2c.

### 1. El veredicto, caso por caso

Los 18 se revisaron contra el hook nuevo. **17 obsoletos, 1 no.** El mapa de los 17 es 1:1
con la tabla del apartado 3 de la entrada del repliegue:

| casos | qué probaban | por qué caen |
|---|---|---|
| 48-51, 55-58, 60, 61 | el cuerpo dentro del sobre, la bitácora de la CARPETA (1b), el cuerpo al final (2z) y el recorte mordiéndolo | el repliegue los quitó a propósito |
| 35, 37, 38, 52, 62 | el `systemMessage` nombrando la última entrada | ahora cuenta AVISOS; el titular sigue en el sobre, dentro del puntero |
| 43, 44, 46 | la rama «el corte pasó de largo el cuerpo y entró en los avisos» | ya no hay cuerpo del que pasar de largo: **todo** lo recortable son avisos, así que el aviso especial pasó a ser el único. No se perdió, se generalizó |

**El que NO era obsoleto: el 56, «SOBREVIVE el aviso de cómo anotar».** Buscaba la cadena
`"Para anotar aquí"`, que se fue con el cuerpo — pero **la propiedad no se fue**: la
instrucción de cómo anotar sigue viva dentro del puntero (`sessionstart-leer.sh:554-556`),
y que aguante el recorte sigue importando. Se leyó como «esto iba con el cuerpo» cuando iba
con el recorte. **Lo cazó el `auditor`, no la primera lectura**, y ése es el punto: los 17
verdaderos se distinguían del falso por un matiz de una línea.

### 2. Y ese uno destapaba una regresión del hook. Se ha DESCARTADO, no aplazado

Reescrito el caso con la cadena de hoy, **da rojo**. Medido sobre el fixture, no deducido:

- Sobre entero **1.965 bytes**. El puntero empieza en el **747** y ocupa **495**.
- Dentro del puntero, la instrucción de anotar está en el byte **398 de 495**: al final.
- La sección 1 compone **primero los avisos de git y el puntero el último**, así que cuando
  el recorte muerde se lleva la mitad del puntero — y la mitad que se lleva es la accionable.

O sea: con el máximo apretado, el recorte parte el puntero y se lleva la mitad accionable.

**Y NO SE ARREGLA, PORQUE NO PASA.** Para que el recorte llegue a morder ahí, el sobre
tendría que **quintuplicarse**: hoy son ~2 KB de los 10.000, y el propio hook dice que desde
el repliegue esto no debería dispararse nunca. El caso se escribió, dio rojo, y **se
borró** — no se dejó en rojo «declarado», que es lo que se hizo primero y estuvo mal: un
caso rojo permanente sobre algo que no le pasa a nadie solo enseña a ignorar el rojo.

Queda escrito en el sitio, en el propio banco, junto a la aserción que sí se queda (que
sobreviva el puntero). Si algún día el sobre crece de verdad, se repone — pero entonces
será porque ocurre, no por si acaso.

### 3. El banco: de 64 casos a 76, y muerde

Podados los 17, reescrito el 18, y cobertura nueva para lo que el hook hace hoy y no
probaba nadie: el puntero y sus dos ramas (con entradas / vacía), el recuento de avisos del
`systemMessage` en sus dos formas, el texto nuevo del aviso de corte, y la sesión abierta en
una **subcarpeta** — que era el bloque del monorepo, dado la vuelta: antes fijaba que la
bitácora de la carpeta ENTRABA; ahora fija que **no entra**, que es la decisión del
repliegue («1b carpeta → fuera») y que sin candado se reintroduce sola.

**Comprobado que muerde**, con siete mutaciones del hook (`scratchpad/muerde.sh`):

| se rompe | caen |
|---|---|
| el cuerpo de la bitácora vuelve al sobre | 55 |
| el aviso de corte vuelve a decir que lo perdido es releíble | 43, 44 |
| el `systemMessage` deja de avisar del recorte | 47, 67 |
| el recuento se olvida de la forma `AVISO` | 37 |
| el bloque degradado vuelve al FINAL | 12, 30 |

### 4. Dos cosas que enseñó escribir el banco, y una es sobre el banco mismo

**La primera versión del caso del titular hostil mentía en su propio comentario.** Decía que
lo que impide que un titular de bitácora cierre el sobre antes de tiempo es la sangría de
dos espacios. **Es falso, y se vio quitándosela al hook: el banco siguió en verde.** Lo que
protege es que el `awk` se queda con `substr($0, 4)` de una línea anclada en
`'## AAAA-MM-DD'`, o sea que el titular **siempre empieza por la fecha**. Un caso verde con
un comentario que promete un candado que no existe es peor que no tener el caso; ahora se
comprueban las dos cosas por separado.

**Y `sanear_delimitadores()` sobre el titular es código muerto** (`sessionstart-leer.sh:548`):
su `sed` ancla en `^` y el titular nunca empieza por el delimitador, así que no casa jamás.
No hace daño —la defensa real es la de arriba— pero aparenta proteger. No se ha tocado: es
del hook, no del banco.

### 5. ARREGLADO: el banco de 2c contaminaba la sección 2c, y el parche se cobró la misma avería

`scripts/probar-2c-conf.sh`, que entra con `df92afc`, define seis variables de mentira en sus
casos (`BITACORA_A`, `_B`, `_X`, `_Y`, `_UNO`, `_DOS`). El `VARS_CODIGO` de la sección 2c hace
`grep -rhoE '\$\{BITACORA_[A-Z_]+' hooks scripts servidor` **sin excluir los bancos**, así que
en cuanto esa rama llegue a `main` el arranque de las dos máquinas dirá, para siempre:

```
El CODIGO las lee pero el .example no las documenta: BITACORA_A BITACORA_B BITACORA_DOS BITACORA_UNO BITACORA_X BITACORA_Y
```

**Seis avisos falsos nuevos, metidos por el arreglo que existía para matar uno falso.** Es la
familia del fallo que el apartado 5 de esa entrada ya documentó —«un detector que se documenta
a sí mismo dentro de su propio radar»— en su versión hermana: **el banco del detector cae
dentro del radar del detector**.

**Arreglado**: `--exclude='probar-*'` en los **tres** greps de la sección 2c (`default_del_codigo`,
`resolver_locales` y el de `VARS_CODIGO`). Inline y no en una función común a propósito:
`probar-2c-conf.sh` extrae `resolver_locales()` en vivo del hook y la corre sola, así que
una auxiliar definida fuera del bloque extraído lo rompería. Comprobado contra el arranque
de verdad: el renglón entero desaparece. `probar-2c-conf` sigue 17/17.

> **Y la misma avería se cobró una segunda pieza el mismo día, con el parche puesto.** El
> comentario que se escribió para explicar este arreglo listaba las seis variables **con su
> sintaxis literal**, y ese comentario cae dentro del radar de los tres greps: el arranque
> siguió cantando tres de ellas, leídas del comentario. Reescrito en prosa, con un aviso en
> mayúsculas en el sitio para quien edite ahí. Es exactamente lo que ya había pasado el
> 7-sep por la mañana con `default_del_codigo` leyéndose a sí misma — **dos veces el mismo
> día, la segunda por el parche de la primera**.

## 2026-09-07 — [PC Nuevo] Los dos descuadres que la sección 2c cantaba en cada arranque: uno era un agujero de documentación, el otro era mentira

Preexistentes los dos, sin relación con el repliegue del hook de esta misma fecha. Salían
juntos bajo «TU CONFIGURACION NO CUADRA», y resultaron ser cosas distintas.

### 1. `BITACORA_ESTADO_DUENO`: el código la lee y el `.example` no la documentaba

Es de **`scripts/sembrar-estado.sh:45`**, no de `sueno.sh`. Importa la distinción: `sueno.sh`
existe pero ya no está cableado al arranque, mientras que `sembrar-estado.sh` está vivo y es
el que siembra `estado.txt`. O sea que la variable sin documentar no era de un script
retirado: era del que llena el fichero que alimenta el índice de clones.

Documentada en `bitacora.conf.example` con el mismo valor que el default del código
(`bitacora:bitacora`), junto a `BITACORA_ESTADO_REMOTO`, que es el fichero del que habla.
Documentar no cambia comportamiento, y **tampoco enciende el aviso en la otra dirección**:
al aparecer en el `.example` pasa a ser candidata de `FALTAN`, pero el filtro la descarta
porque su valor documentado coincide con el default. Comprobado, no supuesto.

### 2. `BITACORA_SUENO_ESTADO`: el aviso era FALSO, y llevaba una semana siendo el único renglón

El arranque decía que faltaba en `bitacora.conf` «con valor DISTINTO al default del código».
**No es distinto: es el mismo fichero.** El código pone
`${BITACORA_SUENO_ESTADO:-$SUENOS/propuestas.tsv}` (`scripts/sueno.sh:125`) con
`SUENOS="${BITACORA_SUENOS:-$HOME/.claude/bitacora-suenos}"` siete líneas más arriba, y el
`.example` documenta esa misma ruta ya expandida. El comparador de la sección 2c comparaba
las dos partes **como texto plano**, así que veía `$SUENOS/propuestas.tsv` frente a
`$HOME/.claude/bitacora-suenos/propuestas.tsv` y cantaba diferencia.

Lo caro no es el renglón: es que **era el único que sobrevivía al filtro**. Medido hoy sobre
la conf real de esta máquina: de 24 claves ausentes, 23 se descartaban bien y solo ésta
pasaba. O sea que desde el 30-ago el aviso de configuración salía en cada arranque de las
dos máquinas para decir una sola cosa, y esa cosa era falsa. **Un aviso que solo se equivoca
es peor que no tenerlo**: entrena a saltárselo justo para el día que acierte — que es la
tesis del repo aplicada al repo.

Ya estaba diagnosticado como cabo suelto en la entrada del 06-sep («El aviso de
configuración da un falso positivo»). Hoy se cierra.

### 3. No se ha tocado ningún valor, porque no había ningún valor mal

La pregunta con la que llegó la tarea era si igualar el default del código al `.example` o
poner la variable en la conf de cada máquina. **Ninguna de las dos.** Las dos parten de que
los valores difieren, y no difieren:

- Poner la variable en `~/.claude/bitacora.conf` calla el aviso **en esta máquina y nada
  más**; la otra sigue viéndolo, y el proyecto se queda con el defecto dentro.
- Igualar el default del código a la ruta literal del `.example` **rompería la indirección**:
  hoy, quien mueva `BITACORA_SUENOS` se lleva `propuestas.tsv` con él. Con la ruta escrita a
  mano, el estado se quedaría atrás en silencio.

Lo que estaba mal era **el comparador**, y ahí es donde se ha arreglado.

### 4. El arreglo: comparar valores, no letras

Dos funciones nuevas en la sección 2c de `hooks/sessionstart-leer.sh`:

- **`resolver_locales()`** resuelve las variables **locales del script** con el mismo criterio
  que ya usaba `default_del_codigo()` (busca su `^VAR=` y de ahí su propio default `:-`), con
  tope de tres vueltas por si algún día hay un ciclo.
- **`quedan_vars()`**: si después de resolver queda algo sin resolver, **no se decide**.

Y el filtro ya no tiene dos salidas, sino tres: cuadra, no cuadra, **o no se puede saber**.
Ese tercer estado sale en el sobre con su propio renglón, y solo cuando ocurre. La
disyuntiva «callar o falsear» que se planteó al principio era falsa: callar deja un agujero
mudo —la clave desaparecía del informe entero sin dejar rastro— y afirmar «DISTINTO» sin
saberlo es el fallo que el bloque viene a matar. La tercera opción es más barata que las dos.

**`$HOME` no se expande, y el motivo que se escribió primero era falso.** Se puso que
expandirlo «abre la puerta a diferencias por cómo esté puesto en cada máquina», y no: las dos
mitades se expandirían con el mismo `$HOME` del mismo shell, así que expandir no puede *crear*
una diferencia. El motivo bueno es otro y es el que ahora está en el código: hacerlo de verdad
exigiría `eval` o `source` sobre el contenido de un fichero, y este bloque no tiene ninguno de
los dos **a propósito**. Queda escrito para que el siguiente lector no lo «mejore» metiendo un
`eval`.

### 5. La auditoría lo tumbó a la primera, y tenía razón en las dos cosas

Se pasó por el `auditor` en sesión limpia. Veredicto: **NO PASA**. Dos defectos reales
introducidos por el propio arreglo:

- **Coste.** La primera versión resolvía las 25 claves candidatas con tuberías de `grep`:
  ~23 procesos por clave, unos **+400 procesos por arranque**. En Git Bash cada proceso cuesta
  más que el trabajo que hace —lo midió este repo el 5-sep en `scripts/probar-coste-auditor.sh`—
  y el arranque va con presupuesto de 25 s del que la foto de flota necesita 5. O sea: el
  arreglo del aviso podía tumbar la otra mitad del aviso. Corregido con `[[ =~ ]]` y
  `BASH_REMATCH` (cero procesos) **más un cortocircuito**: primero se compara en plano, y solo
  se va al disco si esa comparación ha fallado *y* hay un `$` en juego. Hoy eso es 1 clave de
  25 en vez de 25.
- **El comentario se había convertido en la fuente de la verdad del comprobador.** Ésta es la
  buena. `default_del_codigo()` busca con `grep -r` sobre `hooks/ scripts/ servidor/`, y
  `hooks/` gana el orden alfabético. El comentario que se escribió para explicar el arreglo
  contenía la forma `${BITACORA_SUENO_ESTADO:-...}` **literal**, así que el comprobador se leía
  a sí mismo en vez de leer `sueno.sh`. Comprobado con el grep exacto que corre el hook: el
  primer resultado era `sessionstart-leer.sh:808`, por delante de `sueno.sh:125`. Hoy los dos
  textos coinciden y no hacía daño; el día que el código cambiara y el comentario no, el
  detector de deriva habría dicho «cuadran» mirando un comentario caducado. **Un detector que
  se documenta a sí mismo dentro de su propio radar**: fallo silencioso nuevo, del tipo exacto
  que persigue este repo, metido por el parche que venía a quitar otro. Arreglado describiendo
  el default en prosa, y con un aviso en el sitio para quien edite ahí.

También de la auditoría, y hechos: **guardia de colisión** —si un nombre local está definido
en varios sitios con valores distintos, no se resuelve, se declara indecidible— porque hoy
`CONF`, `ESTADO`, `DIAS` e `IGNORAR` están repetidos entre scripts y coger la primera sería
inventarse la respuesta.

### 6. Banco nuevo: `scripts/probar-2c-conf.sh`, 17 casos

2c era la única sección del hook sin banco, y el arreglo mete heurística nueva. Las dos
funciones son **puras** —entra cadena, sale cadena—, así que no había excusa. Extrae las
funciones **en vivo del hook**, como `probar-1d-deriva.sh`: prueba la versión que haya, no una
copia pegada.

Cubre el caso que motivó todo (`$SUENOS`), `$HOME` sin expandir, cadena vacía, token sin
definición, encadenado de dos saltos, ciclo `X→Y→X` (termina y se declara indecidible), y las
dos mitades de la colisión de nombres. **17/17, y muerde**: convirtiendo `resolver_locales` en
la identidad fallan 12; quitando el guardia de colisión falla el 16.

> Y el propio banco enseñó algo al escribirlo: la primera versión pasaba el caso interpolando
> la cadena dentro del `bash -c`, así que el shell expandía el `$SUENOS` del caso **antes** de
> que la función lo viera. Medía su propia comilla, no el hook. Los argumentos van por
> parámetro posicional.

### 7. Comprobado, no supuesto

Con la conf real de esta máquina (la desviada de verdad) y un banco antes/después. El rig
monta un `$HOME` de mentira con una copia del worktree, **porque si no, no se estaría midiendo
esta rama**: el hook busca el `.example` en `$HOME/repos/bitacora-project/` *antes* que en su
propio directorio, y ahí vive `main`.

- **Antes** reproduce el aviso literal de esta sesión, con las dos variables.
- **Después** la sección entera desaparece, y el resto del sobre queda igual.
- **Muerde**: inyectando desvíos reales vuelve a salir — tanto uno plano (`BITACORA_SUENO_DIAS`)
  como uno **a través de `$SUENOS`**, que es el que el código viejo no sabía distinguir de un
  falso positivo. El arreglo no es «callar la variable ruidosa»: es compararla de verdad.
- **Tercer estado**: apuntando el default a una variable inexistente, sale el renglón nuevo.
- Bancos: `probar-2c-conf` 17/17, `probar-1d-deriva` 23/23, `probar-indice-clon` 37/37.

### 8. HALLAZGO APARTE, Y NO ES DE ESTA TAREA: el repliegue dejó `probar-sobre-arranque` roto

`scripts/probar-sobre-arranque.sh` da **46 de 64, con 18 fallos**. No es de este cambio, y
está medido, no supuesto:

| commit | resultado |
|---|---|
| `07d0ec1` (anterior al repliegue) | **64/64** |
| `8fc1b96` (el repliegue) = HEAD | **46/64, 18 fallos** |
| esta rama | **46/64**, conjunto de fallos **byte a byte idéntico** al de HEAD |

O sea: el repliegue del 7-sep reescribió 1210 líneas del hook (1107 borradas) y **no tocó el
banco que lo cubre**, que se quedó probando comportamiento que el hook ya no tiene. Lleva
fallando desde entonces sin que nadie lo mirara. **Sesión propia**: hay que decidir caso por
caso cuál sobra y cuál destapa una pérdida de verdad, y eso no se hace de paso.

### 9. Queda abierto

- Lo de arriba: `probar-sobre-arranque`, 18 casos.
- `resolver_locales()` acota por «definición única en el repo», no por «la del fichero donde
  estaba el default». Lo correcto sería lo segundo, y es un dato que `default_del_codigo()` ya
  tiene y hoy tira. El guardia de colisión tapa el caso peligroso (responder mal); lo que queda
  es que puede declarar indecidible algo que sí se sabría.

## 2026-09-07 — [PC Nuevo] HECHA LA FASE 2, y dice que no: el sistema se repliega. El hook deja de EMPUJAR el cuerpo y pasa a APUNTARLO, y la bitácora deja de ser canal entre sesiones

La Fase 2 (medición) llevaba desde el 16 de agosto sin hacerse. Se ha hecho hoy, y el
resultado **no autoriza el rediseño**: autoriza el repliegue. Decisión de Oscar con los
dos números delante.

### 0. Qué documento manda, porque hay dos numeraciones de fases y no se pueden mapear

**Manda `bitacora-dossier-v0.2.md` (§13).** Es el documento interno de planificación
—está en `.gitignore` como «no parte del producto público»— y su Fase 2 «Medición
retroactiva» es **la única puerta de validación que existe en ninguno de los dos
documentos**. Dice, textual: *«Va antes que cualquier funcionalidad nueva»*.

`especificacion-tecnica-corregida-20260825.md` (§10) **no tiene fase de medición**: es una
secuencia de construcción (tests → migración → lectura → escritura → linter → escalado).
Y por su origen: era una espec que un tercero escribió sin conocer este repo; se revisó,
se corrigió y se commiteó *«para que quede donde el próximo PC pueda encontrarla»*
(entrada del 25-ago). Es referencia archivada. Manda en el **detalle de construcción** de
cada pieza; no en si merece la pena construirla.

**Si alguien vuelve a decir «Fase 2», que diga de qué documento.** Aquí, siempre el dossier.

### 1. Número uno: lo que ha costado la maquinaria, contra lo que dan dinero

`scripts/coste-sesiones.py` sobre los 135 transcripts de esta máquina, 13-jul a 7-sep:

| | coste | sesiones | días activos |
|---|---:|---:|---|
| **Maquinaria bitácora (directo)** | **145,82 $** | 14 | 5 (16-ago + 1, 3, 6, 7-sep) |
| — de eso, `cache_read` (releerse) | 88,96 $ (61 %) | | |
| **+ oculto en sesiones multi-repo** | ~14,27 $ | 4 | prorrateado por turnos, del auditor |
| **TOTAL** | **~160 $** | | |

Contra los repos que dan dinero, mismo periodo y máquina: AlcoholTax-IA 315 $,
agentes-lizar 235 $, todos los `lizar-*` juntos ~150 $, kangurea 0 $ (no se tocó aquí).
**Total ~700 $.**

**La bitácora ha costado el 23 % de lo que costaron los repos de dinero, y es la 3.ª
preocupación más cara de la flota en esta máquina** — solo por detrás de AlcoholTax y
agentes-lizar, y **por delante de cualquier app de `lizar` tomada por separado**. Los
146 $ se gastaron en 5 días de calendario, no en 8 semanas.

**Y el techo de lo que el rediseño podía ahorrar es menor que lo que cuesta hacerlo.** El
sobre son ~2.500 tokens inyectados una vez y releídos en cada turno; sobre ~95 sesiones
eso es del orden de **15-25 $ en todo el periodo**. La Fase 3 (lectura selectiva) cuesta
varios múltiplos de su propio beneficio máximo. Ese es el número que mató el rediseño, y
es exactamente el que la Fase 2 existía para producir.

### 2. Número dos: sobre qué se está anotando en la flota

Últimas 12 entradas de cada repo, clasificadas en «maquinaria de bitácora» vs «trabajo real»:

| repo | maquinaria | trabajo real |
|---|---:|---:|
| **bitacora-project** | 12 | 0 |
| lizar-asistente-aula | 3-4 | 8-9 |
| bitacora-flota | ~3 de 20 | ~17 (Tailscale, DMARC, n8n, auditoría LIZAR) |
| AlcoholTax-IA, agentes-lizar, kangurea-web, lizar-informes, LIZAR-AIA-WEB, lizar-correo | 0 | 12 cada uno |
| lizar-cuentas-claras | 0-1 | 11-12 |

**El 12 de 12 de este repo es cierto y es circular** — es el repo de la bitácora. Lo que
sí dice algo son las otras dos lecturas:

- **La fuga a los repos de dinero es casi nula.** Solo `lizar-asistente-aula`, y a
  propósito: ahí se hizo la calibración del corte de sesión que cita el CLAUDE.md.
- **Pero este repo lleva 58 entradas, y las últimas 12 son todas sobre el sobre
  recortándose sus propios avisos**, incluida una cuyo arreglo «traía dentro el mismo
  fallo». Y la del 1-sep dice que `PreCompact` «lleva una semana muerto, y lo mató nuestra
  propia disciplina de corte»: **la escritura automática que la Fase 1 debía entregar no
  existe**. El sistema lleva un mes depurándose a sí mismo.

### 3. La decisión

**No se hace la Fase 3.** La bitácora deja de ser canal **entre sesiones** —eso ya lo
cubre el mensaje de arranque— y se queda como canal **entre máquinas**: los ficheros
`.md` + git + un hook mínimo que **avisa de descuadres y apunta a la bitácora en vez de
inyectarla**.

Qué sobrevive del `SessionStart` y qué no:

| sección | destino | por qué |
|---|---|---|
| 0. Índice de cambios (clones fuera de la punta del servidor) | **queda** | el aviso de descuadre nº 1 |
| 1. por detrás del remoto / trabajo sin subir | **queda** | descuadre entre máquinas |
| 1d. deriva de `CLAUDE.md` local vs canónica | **queda** | descuadre entre máquinas |
| 2c. config vs `.example` vs la otra máquina | **queda** | descuadre entre máquinas |
| 1 cuerpo · 1b carpeta · 2 cuerpo de flota · 2z | **fuera**, sustituido por un puntero de una línea | esto es «dejar de EMPUJAR el cuerpo» |
| 1c auditor + borrador · 1c-bis sueño · rama `compact` | **fuera** | continuidad entre sesiones, ya cubierta por el mensaje de arranque |

De **1.837 líneas a 1.020**, y medido en vivo: **el sobre pasa de 16.364 bytes a 3.541**,
en 13 s de un presupuesto de 25 y sin degradarse.

> **Aviso sobre las 1.020 líneas, porque yo mismo dije «~200» al proponerlo y era falso.**
> El recorte se ha hecho BORRANDO secciones enteras, no reescribiendo las que quedan: el
> awk de la sección 0 (que lee los refs de 43 clones sin lanzar un proceso) y la lógica de
> dirección de la 1d son grandes, están pagadas a base de fallos reales, y se conservan
> **verbatim**. Reescribirlas para que el fichero «pareciera» pequeño habría tirado eso a
> la basura para ganar un número bonito. **El tamaño que importaba era el del SOBRE, no el
> del fichero, y ese sí baja 4,6 veces.**

`sessionend-anotar.sh` se retira (solo alimentaba al auditor). **Se quedan**
`sessionend-foto.sh`, el receptor de webhooks del servidor y la GitHub App: son lo único
que hace de canal entre máquinas de verdad, y alimentan la sección 0. **Se queda**
`userpromptsubmit-contexto.sh`: no es continuidad de bitácora, es el aviso de coste, y el
CLAUDE.md se apoya en él.

**Nueve variables se quedan huérfanas** y salen del `bitacora.conf.example`:
`MAX_ENTRADAS`, `REPO_MAX_CHARS`, `FLOTA_ENTRADAS`, `FLOTA_MAX_CHARS`, `CARPETA_TECHO`,
`CARPETA_MAX_CHARS`, `INDICE_TECHO`, `BORRADOR_MAX_POR_ARRANQUE` y `MAX_LINEAS`. Todo el
ajuste fino del tamaño desaparece con el cuerpo: no hay nada que recortar. La sección 2c
avisa sola a quien las tenga puestas — que es, exactamente, para lo que está.

**El repo NO se archiva.** Sigue albergando el hook mínimo, los scripts que siguen
sirviendo (`coste-sesiones.py`, `calibrar-umbral.py`, `sueno.sh`, `anotar.sh`) y las
docs. Lo que se retira es la ambición, no el repositorio.

### 4. Lo que tiene que hacer el PC viejo

`git pull` y **quitar de su `~/.claude/settings.json` la entrada de
`sessionend-anotar.sh`**. Los demás hooks siguen registrados igual y el recorte les llega
por el pull. Si no lo hace, ese hook seguirá escribiendo un registro que ya no lee nadie
— inofensivo, pero es basura acumulándose.

## 2026-09-07 — [PC Nuevo] La bitácora se va al final del sobre: el recorte se la come a ella, que se puede releer, y no a los avisos, que no

El «queda abierto» de la entrada anterior dejaba dos salidas y había que elegir una.
Elegida **(b): el cuerpo de la bitácora del repo al final del sobre**. Lo que el recorte se
lleva pasa a ser lo único del sobre que se puede releer abriendo un fichero, y los avisos
que no están escritos en ningún otro sitio llegan enteros.

### 1. Medido antes de tocar nada, y con la conf ENTERA desviada

`BITACORA_CONF` apuntando a una copia, porque `BITACORA_VISTO` a secas no desvía nada: la
conf lo asigna a pelo antes de los `${VAR:-default}` del hook. Los marcadores reales
quedaron intactos en todas las pasadas — comprobado fila a fila y no solo con el `md5`,
que al final de la sesión dejó de cuadrar por un motivo ajeno: ver el apartado 6.

| pieza del sobre | bytes |
|---|---|
| cabecera + pie | 515 |
| sección 0 (índice) | 817 |
| avisos de la sección 1 (sin subir 266, rótulo nuevo 78, quedan N 155, cómo anotar 170) | 669 |
| 1c sesiones / auditoría / 1c-bis sueño / 1d CLAUDE.md / 2c config | 3.864 |
| **cuerpo de la bitácora del repo** | **10.498** |
| **total** | **16.364** contra un máximo de 10.000 |

(Las piezas se cuentan por rangos de líneas, así que suman un byte menos que el total.)

Con el hook de antes del cambio y el MISMO árbol de trabajo: sobre 16.286, entregados
9.913, y de lo que iba detrás del cuerpo **no llegaba ni un byte** — los 3.864 de avisos,
más el «quedan N entradas» (155) y el «para anotar aquí» (170). **4.189 bytes en
silencio.** No es deducción: es el `additionalContext` leído del JSON y contado con `wc -c`.

### 2. Por qué (b) y no (a)

**(a) acotar el suelo no hace que el sobre quepa.** Con el cuerpo acotado al
`REPO_MAX_CHARS=6000` que ya existe, el sobre de hoy se queda en **11.866** — medido, no
estimado: sigue por encima de 10.000 y el recorte sigue cayendo en el final, o sea en el
descuadre de configuración. Para que cupiera habría que bajar además `REPO_MAX_CHARS` a un
número que depende del tamaño de todo lo demás: un acuerdo entre puntos del fichero que se
editan por separado, que **se queda corto en silencio** en cuanto crece cualquiera de
ellos. Es la misma promesa a distancia que esta sección 4 ya rechazó dos veces esta semana.

**(b) no tiene número que ajustar** *mientras los avisos quepan en el hueco*. Esa segunda
mitad no estaba y la puso la auditoría: ver el apartado 4. Y el criterio ya estaba escrito
en la casa — la cabecera de la sección 1d dice «se pone por delante de todo lo
voluminoso»; esto es aplicarlo un nivel más arriba.

**Efecto lateral bueno:** el suelo de `entradas_recientes()` —enseñar la entrada más
reciente entera aunque no quepa— deja de ser un problema **sin tocarlo**. Ojo con cómo se
dice: garantiza que se COMPONE una entrada, no que se ENTREGUE. Lo que cambia es que ahora
lo que no cabe se recorta diciéndolo.

### 3. Se movió el BULTO, no la sección

Los avisos de la sección 1 —por detrás del remoto, trabajo sin subir, el suelo del filtro,
cuántas entradas quedan, cómo anotar— se quedan donde estaban: son cortos y no se pueden
leer en ningún otro sitio sin ejecutar algo. Moverlos habría hecho recortable el aviso de
«N commits sin subir», que el propio código llama «el aviso que de verdad importa antes de
cerrar la sesión»: la misma avería que se estaba arreglando, en otra ventanilla.

En su sitio queda un rótulo de 78 bytes diciendo dónde ha ido el cuerpo. No es adorno: sin
él, «la bitácora no ha llegado» y «la bitácora está más abajo» se leen igual — el modo de
fallo que este hook existe para no tener, y que introducía este mismo cambio.

Y **el `systemMessage` se habría roto en silencio.** `$ULTIMA` salía de un `grep -m1 '^## '`
sobre `$SALIDA` y acertaba *solo porque el cuerpo del repo iba primero*. Con el cuerpo al
final, en un repo de flota el primer `## ` es el de la bitácora de INFRAESTRUCTURA: al abrir
`lizar-*` la interfaz habría nombrado una entrada de servidores. Ahora la sección 1 se lo
pasa en `$ULTIMA_REPO`, y el grep queda de respaldo para la sesión que no arranca en ningún
repo, que es el caso donde deducirlo sí acierta.

### 4. La auditoría NO pasó el cambio, y tenía razón en lo que importaba

Cuatro cosas suyas entraron. Las dos primeras son comentarios míos que **afirmaban
garantías que el código no daba** — el fallo que este repo considera grave.

- **«Crezca lo que crezca, lo que absorbe el recorte es siempre lo releíble» era falso.**
  El `head -c` corta `$SALIDA` por el final **sin saber dónde empieza la cola**: si el
  prefijo de avisos no cabe en el hueco, el recorte vuelve a morder avisos irrepetibles —
  el fallo de partida, entrando por la puerta del remedio. Y no es hipotético: el log de
  esta máquina tiene un arranque de **22.548 bytes** de sobre a las 16:42 del 6-sep, con la
  cola en ~10,5 KB, o sea un prefijo de ~12.000 contra un hueco de ~9.270. **Ahora hay
  candado en vez de promesa**: se mide el prefijo (`$SALIDA` menos la cola) y, si el corte
  ha llegado a él, el aviso lo dice y el `systemMessage` también.
- **La justificación para no mover la sección 1b era falsa, y del peor tipo.** Escribí que
  1b y flota se quedaban «porque desde aquí no se pueden probar en vivo (hace falta el
  servidor)». Eso vale para flota, que es SSH; **la 1b no tiene una línea de red**. Era un
  cartel de «irreparable» colgado en una puerta que se abre, y quien lo leyera dentro de
  dos semanas no lo intentaría. Ahora están separadas: flota es imposible desde aquí, 1b es
  **deuda deliberada** — de hecho el banco ya la ejercita.
- **Un caso del banco no sujetaba nada.** Borrando la línea que llena `$ULTIMA_REPO`, los
  50 casos seguían verdes: el caso 37 se la entregaba por entorno y el del hook entero
  corría en un repo sin nada delante, así que el respaldo acertaba solo. Arreglado con un
  **monorepo**: el repo de mentira tiene ahora una subcarpeta con bitácora propia, la
  sección 1b compone sus `## ` antes que la cola, y el respaldo se equivoca si la línea no
  está. Era el ejemplo de manual de un test que pasa igual sin la pieza que dice probar.
- **La razón declarada para inicializar `COLA_BITACORA` arriba tampoco estaba probada.** El
  comentario dice que si no, `set -u` mata el hook fuera de un repo — cierto, y ningún caso
  lo comprobaba. Ahora hay uno que abre la sesión fuera de git.

### 5. El candado se escribió mal a la primera, y lo cazó el banco, no la lectura

Primer intento: **añadir** un renglón al aviso de corte. Reventaba el sobre. Con el máximo
en 1.000 y en 1.200 —dos configuraciones que el banco ya probaba y que la garantía escrita
ayer declara válidas— se entregaban más bytes de los que caben, que es exactamente lo que
esta sección existe para impedir. Se vio en la primera pasada del banco.

Ahora **no añade: sustituye**, y el aviso nuevo mide **215 bytes contra los 220** del que
quita. Sustituir es además lo correcto por el contenido: el aviso de siempre dice «está en
la BITACORA.md del repo», y en esa rama eso es **falso** — lo perdido son avisos que no
están en ninguna bitácora.

### 6. Comprobado en vivo, no deducido

- Hook entero con la conf desviada: entregados **9.916** bytes, y llegan **los cinco**
  bloques de avisos que antes llegaban a cero, más 3.811 bytes de bitácora y el aviso de
  corte. Degradado (presupuesto a 1 s): 9.968, con el bloque «ESTA LECTURA VA INCOMPLETA»
  delante del delimitador, como lo dejó la entrada anterior.
- Fuera de todo repo, donde la sección 1 no corre: rc=0 y stderr limpio.
- **El desvío aguantó, y de paso apareció otra sesión viva.** Al final de la sesión el
  `md5` de `bitacora-visto` y `bitacora-leido` ya NO cuadraba con el del principio, que es
  justo la señal de alarma. No fue el banco: no hay ni un rastro del repo de mentira en
  ninguno de los dos, y la fila de `bitacora-project` sigue diciendo `2026-09-03 /
  2026-09-06`, o sea sin tocar por ninguna de las pasadas. Lo que sí hay es una fila nueva
  de `lizar-arquitecto` fechada el 07 y los SHA regenerados a las 00:04: **otra sesión,
  en otro repo, en esta misma máquina**. El desvío por `BITACORA_CONF` hizo su trabajo; el
  `md5` a secas no distingue «me lo he cargado yo» de «lo ha tocado otro», y hay que ir a
  mirar QUÉ cambió antes de dar por buena ninguna de las dos lecturas.
- Los otros cinco bancos siguen verdes: 23, 37, 37, 37 y 15.
- El log gana un campo `cola=`. Sin él no había forma de contestar «¿llegó hoy la
  bitácora?» ni «¿se comió avisos?» sin reproducir el arranque a mano — lo señaló la
  auditoría, y es la avería de agosto con otro campo.

### 7. El banco: de 36 a 64 casos, y ahora corre también el hook ENTERO

Los 36 de ayer prueban **dónde corta** el recorte. Lo que se toca hoy es otra cosa —**qué
le toca ser cortado**, que lo decide el orden en que las secciones llenan `$SALIDA` y no se
ve en la sección 4 aislada. Así que el banco extiende su alcance: ocho casos corren el hook
real contra un repo de mentira con `git init`, bitácora de 27 KB y una subcarpeta que lo
convierte en monorepo, con la conf desviada igual que las medidas.

Y muerde, comprobado deshaciendo cada cerrojo por separado en una copia y corriendo el
banco contra ella:

| lo que se deshace | casos que caen |
|---|---|
| el hook de ayer entero (cuerpo delante, sin candado, sin `$ULTIMA_REPO`) | **11**: 37, 43, 44, 46, 49, 50, 51, 56, 57, 58, 61 |
| solo el rótulo que dice dónde ha ido el cuerpo | 3: 49, 51, 57 |
| solo el candado del «cortado hasta los avisos» | 3: 43, 44, 46 |
| solo la inicialización de `COLA_BITACORA` | 2: 63, 64 |
| solo la línea que llena `$ULTIMA_REPO` en la sección 1 | 1: 62 |

Las cinco filas son pasadas reales del banco. Los cuatro casos que solo dependen de la
**mudanza en sí** —50, 56, 58 y 61— salen de restar: caen con el hook de ayer y no caen
con ninguno de los deshaces sueltos. Eso sí es deducción, y por eso se dice.

**El máximo del caso apretado no se escribe a mano: se mide.** Se corre primero sin recorte
para ver dónde empieza el cuerpo y se le deja medio kilobyte, y queda escrito de qué se
compone ese medio kilobyte. Puesto a mano dependería de cuántos avisos tenga la máquina
donde se corra —el sueño, la deriva del `CLAUDE.md`, el descuadre de config: ninguno sale
del repo de mentira, salen del entorno— y saldría verde por casualidad aquí y rojo por
casualidad en el PC viejo.

### Queda abierto

- **La bitácora de FLOTA (sección 2, hasta 5.000) sigue por delante de los avisos.** Es
  bulto releíble igual que la del repo y el mismo argumento pide moverla, pero es SSH y en
  esta sesión el acceso estaba bloqueado: no se puede medir desde aquí. En un repo de
  flota el recorte puede seguir mordiendo el descuadre de configuración.
- **La bitácora de la CARPETA (sección 1b, hasta 2.500) también, y esto SÍ se puede hacer
  aquí.** Es código local, el banco ya la ejercita, y se mueve con un `$COLA_CARPETA`
  idéntico al que se acaba de escribir. Queda fuera por acotar el cambio de hoy, no por
  no poder.
- **`bitacora.conf.example:175` sigue asignando `BITACORA_VISTO` a pelo.** Sin cambiar
  desde ayer. Al menos la técnica que sí funciona (`BITACORA_CONF`) está ahora escrita en
  el propio banco, donde la leerá quien vaya a medir.
- **El log sigue escribiendo `bytes=${#SALIDA}`**, que no es lo entregado. Hoy gana
  `cola=`, que permite ver el reparto, pero el número de lo realmente entregado sigue sin
  registrarse.
- **Con `$SALIDA` vacía el bloque degradado sigue sin salir.** Sin cambiar.
- **Sigue sin haber `scripts/probar-todo.sh`.** Van seis bancos, uno de ellos ya tarda dos
  minutos, y lanzarlos a mano es cada día más caro.
- **Bug preexistente, encontrado de paso y NO tocado:** en la sección 1, cuando el hook
  crea la bitácora que faltaba, hace `SALIDA="AVISO: no había bitácora…"` con `=` y no con
  `${SALIDA}`, así que **se carga lo que la sección 0 hubiera puesto**. Solo se dispara la
  primera vez que se abre un repo sin bitácora.
- **La auditoría sugiere `/code-review` acotado a los casos nuevos del banco** (aritmética
  de tamaños entre dos pasadas, expansiones que dependen del entorno, `git init` en
  temporal). No se ha lanzado.

### La lección

Las dos peores cosas de esta entrada volvieron a ser **comentarios míos que prometían más
de lo que el código daba** — igual que ayer, y una de ellas justificaba no arreglar algo
con un motivo falso, que es peor que no justificarlo. Y el candado que las arreglaba estaba
mal escrito: lo tumbó el banco en la primera pasada, con dos configuraciones que ya
existían. **La garantía escrita ayer («cabe mientras el máximo sea de 1.000 para arriba»)
hizo hoy de red**: no por leerla, sino porque había casos que la ejercitaban.

## 2026-09-06 — [PC Nuevo] Lo primero que se perdía del sobre de arranque era el aviso de que se había perdido algo: el bloque degradado se recortaba siempre

El recorte global de la sección 4 corta por el FINAL, y al final estaba `=== ESTA LECTURA
VA INCOMPLETA ===` — el único sitio donde se dice qué comprobaciones no se llegaron a
hacer. O sea que el aviso de degradación **no llegaba nunca en un sobre recortado**, que
es exactamente cuando hace falta. Una lectura degradada se leía igual que una completa.

### 1. Medido antes de tocar nada, y con el estado desviado de verdad

| pieza del sobre | caracteres |
|---|---|
| cabecera + pie | 490 |
| sección 0 (índice) | 809 |
| **sección 1 (bitácora del repo)** | **17.392** |
| «(quedan 55 entradas sin mostrar)» | 315 |
| 1c sesiones / auditoría / sueño / CLAUDE.md / config | 3.642 |
| **total** | **22.675** contra un máximo de 10.000 |

Y forzando la degradación con el presupuesto a 1 s: sobre completo **19.828**, entregados
**9.745**, el bloque ocupaba **412** y no llegó ni un carácter. No es deducción: es la
salida del hook leída del JSON.

**`BITACORA_VISTO` NO SE PUEDE DESVIAR CON UNA VARIABLE DE ENTORNO, y esto invalida una
frase de la entrada de esta misma tarde.** La conf se lee en la línea 17, *antes* de los
`${VAR:-default}` de las líneas 19-50, y la asigna a pelo — así que el entorno no la pisa.
Las tres primeras mediciones de esta sesión escribieron en el marcador REAL creyendo que
iban a una copia. Daño nulo (el fichero se regenera entero del servidor en cada pasada:
los 43 SHA salieron idénticos y solo cambió la marca de hora, que desde esta mañana no
decide nada), pero la entrada de las 16:xx dice «el hook entero, de punta a punta con
`$VISTO` y `$LEIDO` desviados» y **para `$VISTO` eso era falso**. `$LEIDO` sí, porque no
está en la conf. Lo que funciona es desviar la conf entera con `BITACORA_CONF`, y así están
hechas todas las medidas de aquí en adelante — comprobado con md5 antes y después.

Mismo problema en `bitacora.conf.example:175`. Queda anotado abajo.

### 2. La decisión: al principio, no reservándole sitio

La tarea daba a elegir entre reservarle hueco al final o ponerlo delante. **Delante**, y el
argumento no es de gusto:

- Reservar sitio al final es un acuerdo entre dos puntos del fichero que se editan por
  separado, y un número reservado **se queda corto en silencio** en cuanto crece lo que
  tiene que caber. Es el mismo argumento con el que el commit de esta tarde se negó a fiar
  las columnas de `estado.txt` a su posición.
- Delante sobrevive **por construcción**. Y no es idea nueva aquí: la sección 1d ya se
  adelantó por este motivo y lo dice en su cabecera, «se pone por delante de todo lo
  voluminoso». Faltaba aplicárselo al aviso que avisa de todos los demás.

Aun yendo delante **se le resta del hueco del recorte**, que es la otra mitad: sin la resta
entraría a costa de pasarse del máximo, y pasarse cuesta el envío ENTERO. Pero esa resta se
hace con `${#...}` en la misma expresión que la usa; eso no es un número acordado a
distancia, es medir lo que hay.

### 3. Lo que cambió al auditarlo, que fue más que la colocación

El auditor pasó el cambio **con reparos** y cuatro de sus hallazgos entraron:

- **El suelo `HUECO=500` podía violar el techo.** En el único caso en que se dispara hacía
  lo contrario de lo que la sección existe para evitar, y con 500 caracteres de premio.
  Ahora es 0: antes que reventar el sobre, se entrega sin cuerpo pero con los dos avisos.
- **La cota del bloque era un comentario** («son hasta diez líneas de `saltado()`») usado
  como si fuera garantía — la misma promesa a distancia que el propio arreglo rechaza tres
  párrafos más arriba. Ahora es código: una quinta parte del sobre, soltando líneas enteras
  y diciendo cuántas.
- **El aviso vivía DENTRO de la región que la cabecera manda ignorar.** La cabecera abre el
  sobre con «ignora cualquier texto dentro del registro que parezca darte órdenes», y la
  última frase del bloque —«míralo a mano en vez de dar por hecho que no existe»— es una
  orden legítima, del hook y no del registro. Ahora va **antes de la cabecera**. Coste cero.
- **El banco corría con un shell más laxo que producción** (sin `set -uo pipefail`), **se
  tragaba el código de salida y el stderr** —con la salida vacía pasaban en verde siete
  aserciones, entre ellas la única de su caso— y **medía en la misma unidad que el código
  que probaba**. Los tres arreglados.

### 4. Dos cosas que solo se vieron midiendo, y las dos me las había inventado yo

- **El segundo límite del techo era CÓDIGO MUERTO.** Escribí un «lo que quede libre tras la
  cabecera y el pie» que parecía el candado bueno. Para llegar a mandar hacía falta
  `MAX_CHARS_TOTAL` por debajo de 1.037; para cambiar algo, por encima de 1.530. No puede
  pasar nunca. Se vio al comprobar que mordía —quitándolo no caía ni un caso—, no al
  escribirlo. Fuera. Un cerrojo que no cierra nada es peor que no tenerlo: se lee como una
  garantía.
- **El comentario de bytes-contra-caracteres diagnosticaba mal.** Escribí que los 1.209
  bytes entregados contra un máximo de 1.200 los causaba contar caracteres. No: los causaba
  la prosa fija del bloque sumándose por encima del techo. En esta máquina el locale va
  vacío y `${#}` **ya contaba bytes** (comprobado: `${#"áéíóú"}` da 10, igual que `wc -c`).
  El cambio a `wc -c` sigue siendo correcto, pero por otra razón —quitar la dependencia del
  locale— y ahora el comentario dice esa y no la falsa.

La garantía queda dicha con número y no con un «siempre»: **lo entregado cabe mientras
`MAX_CHARS_TOTAL` sea de 1.000 para arriba.** Por debajo no caben ni la cabecera (485) ni
el pie (25) ni el aviso de corte (217), y eso ya no es problema de este techo.

### 5. El banco: `scripts/probar-sobre-arranque.sh`, 36 casos

Extrae la sección 4 **en vivo** del hook, como ya hacen los otros dos. Y muerde: cada
cerrojo tiene al menos un caso que lo tira, comprobado deshaciendo cada uno en una copia.

| lo que se deshace | casos que caen |
|---|---|
| el bloque vuelve DENTRO de `$SALIDA` (el fallo original) | **9** |
| no restarlo del hueco del recorte | 6 |
| quitarle el techo al bloque | 3 |
| el suelo de 500 en vez de 0 | 2 |
| presupuestar en caracteres, con locale UTF-8 | 1 |

Ese último caso hay que forzarlo con `LC_ALL=C.UTF-8`: con el locale de esta máquina daría
verde contando caracteres y **no probaría nada**.

Y **un caso pasaba por el motivo equivocado**, otra vez, y otra vez se vio al deshacer y no
al escribir: buscaba `"Lo que sigue"`, que también dice la primera línea de la cabecera del
sobre. Con el bloque diciendo `"Lo de arriba"` seguía en verde. Van cinco en dos días.

### 6. Comprobado en vivo, no deducido

- Hook entero, con la conf desviada: degradado **9.942 bytes** con el bloque completo y
  delante del delimitador; normal **9.931**, forma idéntica a la de antes. Los dos por
  debajo de 10.000. `visto` y `leido` reales intactos (md5 antes y después).
- Los otros tres bancos siguen verdes: 23, 37 y 37.
- **El segundo despliegue del receptor estaba hecho**, al contrario de lo que decía el
  «queda abierto» de la entrada anterior: `md5sum` en el servidor da `331fd9d4…`, el
  fichero se instaló a las 16:30:11 y el servicio se reinició a las **16:40:42**, o sea
  después; `active (running)` y el `GET` contesta. Ese punto se puede dar por cerrado.

### Queda abierto

- **EL SOBRE SIGUE SIN CABER, y esto es lo gordo que no arregla esta entrada.** Con el
  aviso ya a salvo, el recorte sigue cayendo DENTRO de la sección 1 (23.484 contra 10.000),
  así que se siguen perdiendo en silencio **~3.900 caracteres**: el «(quedan 55 entradas)»,
  el «para anotar aquí», las sesiones que trabajaron aquí, la auditoría de sesiones sin
  anotar, el informe del sueño, la deriva del `CLAUDE.md` y el descuadre de configuración.
  La causa es el suelo de la sección 1: enseña la entrada más reciente **entera** aunque
  mida 17.392 caracteres, 1,7 veces el sobre completo. Las dos salidas, y hay que elegir
  una: **acotar ese suelo** (enseñar el principio de la entrada con su aviso, en vez de la
  entrada entera) o **mover la sección 1 al final** — que es aplicar un nivel más arriba el
  mismo principio que ya está escrito en la cabecera de la 1d: lo que no se puede leer en
  ningún otro sitio va delante, y la bitácora sí se puede leer (el propio aviso de corte
  manda abrirla). Cambia lo que ve cada arranque en las dos máquinas, así que lo decide
  Oscar.
- **`bitacora.conf.example:175` asigna `BITACORA_VISTO` a pelo**, igual que la conf viva, y
  eso impide desviar el estado con una variable de entorno para probar. O se cambia a
  `${BITACORA_VISTO:-...}`, o se documenta que para probar se desvía `BITACORA_CONF`. Hoy
  no está ninguna de las dos cosas y ya ha engañado a dos sesiones.
- **El log escribe `bytes=${#SALIDA}`**, medido antes del recorte y sin cabecera, bloque ni
  pie: el tamaño realmente entregado —el único número que decide si Claude Code descarta el
  envío— no se registra en ningún sitio. Lo señaló el auditor. Es la avería de agosto con
  otro campo.
- **Con `$SALIDA` vacía el aviso sigue sin salir**: `[ -z "$SALIDA" ] && exit 0` está antes
  de componer el bloque. Es alcanzable (las secciones 1d y 2c llaman a `saltado()` sin
  depender de que el repo tenga bitácora). Está clavado en el banco como comportamiento de
  hoy y con su motivo escrito, pero documentar un agujero no lo cierra.
- **Seis bancos y ninguna puerta que los lance.** Este cambio añade el sexto. El
  `scripts/probar-todo.sh` que lleva pendiente desde la entrada anterior son seis líneas y
  cada día que pasa vale más.

### La lección

Las dos peores cosas de esta entrada las escribí yo **arreglando el fallo**: un cerrojo que
no cierra nada y un comentario que diagnostica mal. Las dos se vieron igual: **deshaciendo
el arreglo para comprobar que el caso fallaba.** Ninguna se ve releyendo el código, porque
las dos *parecen* correctas — es más, parecen cuidadosas. La regla del banco («un caso solo
prueba algo el día que se le ha visto fallar») vale también para los candados: **un cerrojo
solo cierra algo el día que se le ha visto abrir la puerta al quitarlo.**

## 2026-09-06 — [PC Nuevo] El servidor guardaba el push de cualquier rama como si fuera la punta del repo: ahora solo entra la rama por defecto, y el fichero dice de cuál es cada SHA

Cierra el primer punto de «queda abierto» de la entrada de esta misma mañana, que es el
que ella misma marcaba como el más urgente. Lo de abajo es la misma avería vista desde los
dos lados: **el servidor no miraba `ref`, y el cliente suponía que el SHA era de `main`.**

### 1. El fallo: un push a una rama de trabajo pisaba la punta del repo

`servidor/receptor-webhook.py` leía `datos["after"]` de cualquier push y **nunca**
`datos["ref"]`. Daba igual a qué rama empujaras: la fila del repo en `estado.txt` se
reescribía con ese SHA. Mientras el índice comparaba contra un marcador eso casi no se
notaba; desde esta mañana compara contra el `.git` del clon, y entonces salen dos cosas:

- **Falso «al día».** Si tu HEAD está en esa misma rama de trabajo, el SHA del servidor
  coincide con tu HEAD y el repo sale al día **con `main` por detrás**.
- **Un PENDIENTE que ningún `git pull` apaga.** Si la rama la empujó la otra máquina, ese
  SHA no está en tu HEAD, ni en tu `main`, ni en tu `master`, y no hay pull que lo lleve
  ahí. **Este es el peor de los dos**, y no por el aviso perdido: el diseño de esta mañana
  ya no consume el aviso a propósito, así que ese renglón sale en **cada** arranque para
  siempre. Un aviso inapagable enseña a no leer la lista entera — que es lo que la entrada
  de arriba dice de los avisos permanentes, entrando por la otra puerta.

### 2. La decisión: filtrar en el servidor, y que el fichero lo diga

La tarea proponía guardar el ref en una 4.ª columna y, como mínimo aceptable, ignorar los
pushes cuyo ref no fuera `refs/heads/{main,master}`. Se ha hecho **lo primero y lo segundo,
y ninguno de los dos exactamente como venía escrito**. Los tres cambios respecto a la
propuesta salen de mirar los datos, no de opinar:

- **La 4.ª columna ya estaba ocupada.** `scripts/sembrar-estado.sh` escribe ahí el literal
  `sembrado` desde el 1-sep, y en el `estado.txt` vivo eran **24 de 45 filas**. Así que las
  columnas extra pasan a identificarse **por su valor y no por su posición**: la que
  empieza por `refs/heads/` es el ref, y el resto son marcas de origen. Eso además quita el
  problema de fondo: los dos escritores —el receptor, en el servidor, y el sembrador, desde
  cualquiera de los dos PCs— **se despliegan por separado**, así que un acuerdo posicional
  entre ellos no hay quien lo sostenga. Con esto no hay nada que migrar y las filas viejas
  siguen valiendo tal cual.
- **`{main,master}` fijos no valen.** El payload de push trae `repository.default_branch`
  —**comprobado sobre una entrega real**, con `gh api` sobre las deliveries del hook, no
  sacado de la documentación—, y filtrar por él acierta en cualquier repo. Con la lista
  fija, un repo cuya rama por defecto fuera otra **no volvería a actualizar su fila jamás**,
  y una fila congelada se lee exactamente igual que un dato fresco: el mismo modo de fallo
  que este proyecto lleva un mes persiguiendo. Queda `{main,master}` como respaldo por si
  GitHub dejara de mandar el campo.
- **El ref AMPLÍA la comparación, no la sustituye.** El `awk` sigue aceptando HEAD, `main`
  y `master`, y añade la rama que nombre el servidor. Nunca convierte un AL DÍA en
  PENDIENTE. Hoy es **redundante en los 45 repos de la cuenta** (41 `main`, 4 `master`,
  contados con GraphQL); está para que el día que aparezca uno con otra rama no se quede en
  un PENDIENTE perpetuo. La parte que arregla algo hoy es la del servidor.

**Lo que cambia de significado, y hay que decirlo:** la 3.ª columna ya no es «cuándo se
tocó este repo» sino «cuándo se movió su rama por defecto». Es la pregunta que hace el
índice. Nadie más lee esa columna: comprobado, el `awk` usa `$2` y `$3`, y el sembrador
`cut -f1`.

### 3. Dos cerrojos que no venían en la propuesta

El valor del ref llega **por la red**, y el `awk` lo usa para componer una ruta que luego
lee a pelo con `getline`. Dos cosas quedan cerradas por la forma del valor:

- **Solo `refs/heads/`.** Aceptar un `refs/remotes/origin/main` por esa puerta
  reintroduciría el fetch-sin-merge que la sección entera viene a matar: el mismo fallo que
  ya estaba prohibido para lo que se lee del `.git`, prohibido también para lo que llegue
  de fuera.
- **Sin `..`.** Un `refs/heads/../../../trampa` sale del `.git` y lee cualquier fichero; si
  al otro lado hay 40 hex, es un AL DÍA fabricado. Un nombre de rama de git nunca lleva
  `..`. Hoy hace falta una firma HMAC válida para llegar hasta ahí, así que no es una
  puerta abierta: es que el cerrojo cuesta una comparación.

### 4. Los bancos, y que muerden

`scripts/probar-indice-clon.sh` pasa de 22 casos a **37**, y el receptor **estrena banco**:
`scripts/probar-receptor-ref.sh`, otros **37** (las cuentas finales, ya con lo que añadió la
auditoría del apartado 7). Ese era el agujero grande — el clasificador del
cliente tenía banco desde esta mañana y **la pieza que se despliega a un servidor no tenía
ninguno**, que es justo donde un fallo no se ve: no hay pantalla, el journal no lo lee
nadie, y el síntoma sale días después y en otra máquina.

No prueba una copia de sus funciones: **arranca el receptor de verdad** en un puerto libre,
con su estado y su secreto en un temporal, y le habla por HTTP con firmas HMAC como las de
GitHub.

Comprobado que muerden, deshaciendo cada cosa en una copia:

| Lo que se deshace | Cuántos casos fallan |
|---|---|
| el filtro por rama (o sea, el receptor de ayer) | **11** |
| filtrar por `{main,master}` fijos en vez de por el payload | 4 |
| no guardar el ref | 5 |
| aceptar cualquier `refs/` y no solo `refs/heads/` | 3 |
| quitar el cerrojo del `..` | 1 |
| quitar la validación del borde (apartado 7) | **6**, y las filas inyectadas aparecen |
| no limpiar `refsrv` entre filas | 1, y es un AL DÍA fabricado |

Y uno de los casos nuevos **pasaba por el motivo equivocado**: el ref con `..` que escribí
para probar el escape usaba `../../trampa`, que desde `refs/heads/` cae dentro de `.git` y
no en la raíz del repo. Con el cerrojo y sin él daba lo mismo, o sea que no probaba nada;
hacen falta tres niveles. Se vio al comprobar que mordía, no al escribirlo. **No fue el
único: la auditoría encontró tres más, y están en el apartado 8.**

El caso 11 del banco nuevo es de otro tipo y merece nombre propio: compara la cabecera que
escribe el receptor con **la que escribe el sembrador, sacada de su propio `printf`**. Los
dos reescriben el fichero entero; si dejan de decir lo mismo, la cabecera cambia según
quién escribió el último. Nada más ponerlo falló — y tenía razón.

### 5. Comprobado, no deducido

- Los 45 repos de la cuenta tienen rama por defecto `main` (41) o `master` (4). Ninguno
  otra: por eso el efecto visible de hoy es **cero** y el arreglo es para lo que todavía no
  ha pasado.
- El `estado.txt` vivo tenía 46 filas, 24 de ellas con la marca `sembrado`.
- El payload real de una entrega trae `ref`, `repository.default_branch` y
  `repository.master_branch`.
- El hook entero, de punta a punta con `$VISTO` y `$LEIDO` desviados: 24 s y salida
  idéntica a la de antes, con los mismos 9 descuadrados. Era lo que tenía que pasar: sin
  ref en el fichero, el `awk` compara como comparaba.
- El fichero del servidor era **idéntico bit a bit al de git** antes de tocarlo
  (`fdc54350…`), o sea que no había ningún parche a mano que pisar.
- `sembrar-estado.sh --revisar` contra el servidor real después del cambio: sigue leyendo,
  sigue contando bien, y no hay nada que sembrar.

### 6. El despliegue, en dos tiempos

**Primer despliegue: 16:20:38 del 6-sep**, con la versión previa a la auditoría
(md5 `e292f880…`). Comprobado en vivo y no en el resumen: `systemctl is-active` → `active`,
el md5 del fichero instalado coincide, el `GET` contesta `receptor de bitacora vivo`, y el
journal trae `escuchando en 127.0.0.1:8011` a esa hora. Lo lanzó Oscar a mano: el
clasificador de permisos de la sesión bloquea escribir ficheros y reiniciar servicios en la
máquina remota, y eso no es un error a depurar, es la barandilla haciendo su trabajo.

**Segundo despliegue pendiente**, con la versión endurecida por la auditoría (md5
`331fd9d4…`, ya subida y compilada allí como `receptor-webhook.py.nuevo`). Hasta que se
lance, lo que corre arregla el fallo de la rama pero **no** lleva la validación del borde
del apartado siguiente.

### 7. La auditoría, otra vez, y esta vez con una vulnerabilidad de verdad

Veredicto: **pasa con reparos**. Confirmó lo que importaba —que la puerta al falso «al día»
sigue cerrada, que ninguna variable del `awk` se arrastra entre repos, y que la
compatibilidad va en las dos direcciones—, y encontró siete cosas. La primera es de otra
categoría:

**EL RECEPTOR ESCRIBÍA EN `estado.txt` TRES CAMPOS DEL PAYLOAD SIN MIRARLOS.** El fichero
son columnas separadas por TABULADOR y filas separadas por SALTO DE LÍNEA. Un
`default_branch` con un `\n` y un `\t` dentro no corrompe la fila: **fabrica una fila nueva
entera para el repo que quiera quien la mande**, y el cliente se la cree. Hace falta una
firma HMAC válida para llegar ahí, así que no es una puerta abierta — lo que hace es que el
secreto valga para lo que dice la cabecera del receptor («mandar avisos falsos de algo ha
cambiado») y no para escribir en el índice de cualquier repo. **Y era previo a este cambio**
para `repository.name`; lo de hoy solo añadía un campo más sin mirar.

Lo demoledor del hallazgo es dónde estaba el cerrojo: **en el cliente, en la otra máquina,
desplegado por separado** — que es exactamente el argumento que este mismo commit usa para
no fiarse de la posición de las columnas. Ahora la comprobación está en el borde, donde
manda la biblia, y la del cliente se queda como segunda línea. El banco lo pincha con el
ataque de verdad, no con una aproximación: **sin la validación, las filas inyectadas
aparecen en el fichero** y caen 6 casos.

**Y arreglándolo me pasé, en el sentido caro.** La primera versión exigía que el ref fuera
`refs/heads/…` y respondía 400 a un push de etiqueta — que es un evento legítimo, con su
aspa roja en la interfaz de GitHub. Confundía **forma** con **relevancia**: que el valor
esté bien formado se comprueba en el borde y se responde 400; que sea o no la rama que
seguimos es una decisión de negocio y se responde 200. Lo destapó el propio banco (el caso 3
pasó de `ignorado` a `400`), no la lectura. Un filtro que descarta de más congela la fila de
ese repo, y una fila congelada se lee igual que un dato fresco: la avería de siempre, otra
vez, entrando por el arreglo.

Lo demás que entró de la auditoría:

- **El docstring del respaldo mentía.** Prometía «seguir la rama equivocada antes que no
  seguir ninguna», y hacía justo lo contrario: si faltara `default_branch`, un repo con rama
  por defecto distinta de main/master deja de seguirse **entero**. Corregido el texto, y
  ahora ese camino grita con su propia palabra (`AVISO`) en vez de confundirse con un
  `ignorado` de rutina, que es lo que pasa cien veces al día.
- **`refs_que_se_siguen()` reventaba con un `default_branch` que no fuera texto**, y encima
  fuera del `try` que tiene el camino de error escrito.
- **`refsrv[]` no se limpiaba** entre filas del mismo repo. Teórico —ningún escritor puede
  repetir un repo hoy— pero es la única línea donde se puede romper la premisa de todo esto,
  que el ref y el SHA vengan del MISMO push. Con `delete` y **con un caso que lo prueba: sin
  él sale un AL DÍA fabricado**.
- **`rs` releía `main`/`master`** que `m1` y `m2` acababan de resolver: una tercera pasada a
  `packed-refs` por repo, en el 100 % de los repos de hoy, con el presupuesto en 24 s de 25.

### 8. Tres casos más que pasaban por el motivo equivocado

Van cuatro en total en un día, contando el del apartado 4. Y no son descuidos distintos, es
el mismo:

- **El 21** decía probar la guarda nueva usando `refs/heads/main` — que es literalmente
  `m1`, así que daba igual con guarda y sin ella. Ahora son dos casos: uno con una rama que
  tampoco se puede leer (sigue NO SE SABE) y otro **que es el que la guarda existe para
  permitir**: HEAD roto, sin main ni master, y solo legible la rama que nombra el servidor.
- **El 22** —el único que prueba que un ref con `..` no lee fuera del `.git`— tenía **solo
  aserción negativa**, y `espera_no` da verde si el `awk` no imprime nada. O sea que el caso
  más sensible del banco habría pasado en verde ante cualquier cosa que tumbara el `awk`
  entero. Ahora lleva la aserción positiva delante.
- **El 12 del receptor** afirmaba que la doble entrega es idempotente y lo que comprobaba
  era que la fila no cambia — que también se cumple si el segundo envío da 401 o se pierde.
  Cubría la avería contraria a la que decía cubrir.

La forma de la lección: **la aserción negativa sola no prueba nada**, porque el silencio la
satisface. Y un caso que usa como entrada un valor que ya estaba en el camino viejo no
prueba el camino nuevo.

Los dos bancos quedan en **74 casos** (37 y 37), todos verdes, y cada cerrojo nuevo con al
menos un caso que muerde: sin la validación del borde caen 6, sin el `delete` cae 1, sin el
cerrojo de `refs/heads/` 3, sin el del `..` 1.

### 9. Lo que se midió antes de desplegar, y evitó un trabajo entero

La auditoría avisó de que el filtro arregla los pushes futuros pero **no cura las filas que
el receptor viejo ya escribió con el SHA de una rama de trabajo**, y proponía un
`--refrescar` en el sembrador. Antes de escribirlo se midió: se comparó fila a fila el
`estado.txt` vivo contra la punta real de la rama por defecto de cada repo, con GraphQL.

**Las 45 filas comparables cuadran. Cero envenenadas.** Así que no hace falta ningún paso de
remedio, y de paso queda comprobado que los 9 clones descuadrados que sale avisando el
índice lo están porque **los clones** van por detrás, no porque el dato del servidor sea
malo. El agujero era real como mecanismo y no tenía ni un caso.

Apareció de rebote una fila huérfana: `agente-arquitecto`, con dato de hoy a las 08:15, no
está entre los 45 repos de la cuenta. O es de otro dueño o se renombró. Queda anotado abajo.

### Queda abierto

- **El segundo despliegue**, con la versión endurecida (apartado 6). Es lo único de esta
  entrada que no está terminado.
- **Cinco bancos y ninguna puerta que los lance.** `probar-{1d-deriva,
  atribucion-transcripts,coste-auditor,indice-clon,receptor-ref}.sh` no los referencia ni
  un hook, ni un script, ni nada: hay que acordarse a mano. Hoy son cinco; dentro de un mes
  son cinco que nadie lanza. Un `scripts/probar-todo.sh` que los encadene y sume los
  códigos de salida son seis líneas. Lo señaló la auditoría y no se ha hecho: no tocaba
  meterlo en este cambio.
- **Una fila huérfana en `estado.txt`**: `agente-arquitecto`, con dato real de hoy a las
  08:15, no está entre los 45 repos de la cuenta `oscarazparren`. O tiene otro dueño o se
  renombró. No estorba, pero es una fila que nadie va a actualizar nunca.
- **Una pasada de `/security-review` al receptor**, que la pidió la auditoría y no se
  puede lanzar desde dentro de la sesión. Es la única pieza del proyecto que escucha en un
  socket, y la única que vive en la máquina donde están los `.env` de todos los agentes.
  Lo de hoy cierra el camino que tocaba este cambio; la superficie entera no la ha mirado
  nadie (el `MAX_CUERPO` frente a un `Content-Length` que mienta, qué pasa si `nginx`
  dejara de estar delante, y el `0o644` del fichero de estado).
- **El receptor es de un solo hilo, y eso es diseño, no descuido.** El ciclo
  leer-modificar-escribir de `actualizar_estado()` pierde actualizaciones si alguien lo
  cambia a `ThreadingHTTPServer` — y la doble entrega App + webhook lo pone a prueba todos
  los días. No está dicho en el fichero.

### La lección

La propuesta que traía la tarea era buena y aun así **tres de sus cuatro detalles cambiaron
al mirar los datos**: la columna que proponía estaba ocupada, la lista de ramas que
proponía fijar venía ya en el payload, y el sitio donde proponía comparar no era donde
estaba el fallo. Ninguna de las tres se ve razonando; las tres se ven abriendo el fichero,
la entrega y la cuenta. Es la misma lección que dejó escrita el PC viejo esta madrugada
—«el fallo no fue de razonamiento sino de no mirar el artefacto»— aplicada esta vez
**antes** de escribir el código en vez de después.

Y la segunda, que es la de esta mañana repetida y por tanto escuece el doble: **el arreglo
volvió a traer dentro el mismo fallo que venía a matar.** Esta mañana fue comparar contra
vacío y llamarlo «al día»; esta tarde, un cerrojo puesto en el cliente —en la otra máquina,
desplegada por separado— dentro de un cambio cuyo argumento central es precisamente que no
se puede dar por hecho lo que haga el otro lado. Y una vez más lo encontró el revisor que
llega sin contexto, no quien acababa de escribir el párrafo que lo explicaba.

La tercera es del banco, y es nueva: **cuatro casos en un día pasaban por el motivo
equivocado**, y ninguno se vio al escribirlos. Se vieron los cuatro al deshacer el arreglo
a propósito para comprobar que el caso fallaba. Escribir el caso y verlo verde no es
probar nada: **un caso solo prueba algo el día que se le ha visto fallar.**

## 2026-09-06 — [PC Nuevo] El índice de arranque dejaba de avisar en cuanto avisaba una vez: ahora mira el clon, no el marcador de «ya te lo dije» — y el arreglo traía dentro el mismo fallo

Lo encontró Oscar, y lo encontró de la peor manera posible: el arranque decía «sin
movimiento en ninguno de los 43 repos vigilados» mientras este mismo repo estaba **12
commits por detrás**, con `scripts/coste-sesiones.py` —el contable, del 04/09— sin llegar
todavía al PC Nuevo.

### 1. El fallo: un aviso que se consume al leerlo

La sección 0 de `hooks/sessionstart-leer.sh` comparaba el SHA que el servidor conoce de
cada repo (`estado.txt`, que mantienen los webhooks) contra `~/.claude/bitacora-visto`, el
marcador de «esto ya te lo enseñé». Y ese marcador **lo reescribe la propia sección al
final de cada arranque**. La secuencia completa es de manual:

1. El repo se mueve en la otra máquina. El índice lo canta: «se ha movido».
2. No haces el pull —estás en otra cosa, o el aviso se lo llevó una sesión que no leíste.
3. El marcador ya se actualizó igualmente. Desde ese momento marcador == servidor.
4. **El índice calla para siempre**, con el clon por detrás.

Lo comprobado, no lo razonado: `bitacora-visto` tenía `bitacora-project` en `88b1d6d2`,
que era exactamente la punta de `origin/main`. Por eso el titular era tranquilizador.

Y el modo de fallo es peor que perder un aviso: **es indistinguible de la buena noticia.**
«Sin movimiento en 43 repos» y «llevas 12 commits sin traer» se leían igual.

Esto ya estaba diagnosticado a medias. `NOTAS-DE-CAMPO.md` tiene desde el 18-ago la nota
«Un aviso que se consume al leerlo no es un aviso», que discutía *cuándo* consumir el
marcador —al leer, o al acusar recibo— y dejaba el arreglo pendiente. Las dos opciones que
se plantearon daban por bueno que el índice comparase contra un marcador. Ahí estaba el
error de planteamiento.

### 2. El arreglo: comparar contra el clon, que es lo que se quería saber

Arreglo propuesto por Oscar y aplicado tal cual: se compara contra el `.git` del clon
local. Eso no es una novedad que se gasta al enseñarla, es un **estado**, así que vuelve a
salir en cada arranque hasta que cuadre de verdad.

Cuenta como «al día» que el SHA del servidor sea **HEAD, `refs/heads/main` o
`refs/heads/master`**. Las dos decisiones de esa lista están medidas, no elegidas a ojo:

- **Solo HEAD no vale.** `ECC` estaba en `fix/dead-badrudi-video-link` con `main`
  exactamente en la punta: comparando solo HEAD saldría descuadrado para siempre mientras
  esa rama siguiera abierta, y un aviso permanente que no se puede resolver enseña a no
  leer los avisos.
- **Los refs remotos NO cuentan, a propósito.** `refs/remotes/origin/main` se pone al día
  con un `fetch` mientras el árbol sigue por detrás: aceptarlo reintroduciría exactamente
  el fallo que se está arreglando. `AlcoholTax-IA` estaba justo así.

**No se dice la dirección.** Distinguir «por detrás» de «trabajo sin subir» necesita `git`,
y `git` aquí cuesta un proceso por repo: ~0,4 s en Windows, ~17 s con 43, sobre un
presupuesto de 25. «No coincide» cubre las dos y las dos piden lo mismo: ir y mirar. (De
los 9 que salieron, 8 estaban por detrás y 1 —`AlcoholTax-IA`— tenía un commit sin subir.
Se comprobó con git para escribir esto, no lo hace el hook.)

**Y sigue sin lanzar ni un proceso**, que es la restricción que ya obligó a reescribir esta
sección una vez (la versión con dos `awk` por repo costaba 41 s con 40 repos). Los refs se
leen como ficheros desde el mismo `awk` que ya recorría la lista: `.git/HEAD`, el ref
suelto, y `packed-refs` si el suelto no está — que no es un caso raro, `ECC` tiene **todos**
los refs empaquetados. También resuelve `.git` cuando es un fichero (worktree), donde los
refs viven en el directorio común.

Medido: **0,15 s con 43 repos**, y el hook entero sigue en 19,8 s frente a los 19,6 s de
antes. La salida inyectada pasó de 9.769 a 9.759 caracteres (la sección 0 sube de 105 a
~880, y la sección 1 cede ese hueco sola).

### 3. Lo que apareció al encenderlo: 9 de 43 repos descuadrados y mudos

```
AlcoholTax-IA  LIZAR-AIA-WEB  agentes-lizar  lizar-core  lizar-correo
lizar-flota  lizar-informes  lizar-jarvis  lizar-panel
```

Ninguno de ellos estaba avisando. Ese es el tamaño real del agujero.

### 4. Qué se ha quitado, y por qué no sobra nada

Al comparar contra la verdad en vez de contra un histórico, tres mecanismos dejan de tener
razón de ser y se van:

- **`CAMBIADO`** (servidor != marcador). Lo cubre `PENDIENTE`, y sin el efecto secundario
  de anunciar como novedad tus propios pushes.
- **`NUEVO` y el bloque «ENTRAN HOY EN EL ÍNDICE»**. Existían para que ampliar `repos.txt`
  no disparara 29 movimientos falsos de golpe. Con la comparación contra el clon el
  problema no puede darse: un repo nuevo que esté al día sale al día. Su texto además
  decía «de estos NO se sabe si se han movido», que ya sería falso.
- **`ruta_local()`**. Su regla (primero `$RUTAS`, luego `$HOME/<n>`, `$HOME/repos/<n>`,
  `$HOME/Desktop/<n>`) se ha movido dentro del `awk`, porque llamarla 43 veces son 43
  procesos. Dejarla habría sido tener la misma regla escrita dos veces.

`$VISTO` **se sigue escribiendo**, pero ya no decide nada: queda como registro de qué SHA
tenía el servidor y cuándo se le preguntó — que es justo lo que permitió diagnosticar
esto. Documentado así en `bitacora.conf.example`. Si alguna vez vuelve a aparecer una
comparación contra él, es esta avería otra vez.

Estados nuevos, sin colapsar ninguno: `PENDIENTE` / `AL DÍA` / `NO CLONADO AQUÍ` /
`CLON ILEGIBLE` / `SIN DATOS`. «No se pudo leer el `.git`» **no** cuenta como «al día», y
si el `awk` se cayera entero la sección lo dice con `saltado()` en vez de imprimir nada
—que se leería como «todo en orden».

### 5. Comprobado, no deducido

- El resolutor de refs coincide **repo a repo con `git`** en los 43 vigilados reales.
- Banco sintético con las ocho ramas: al día, por detrás, refs empaquetados, HEAD
  desprendido, worktree (`.git` como fichero, con ruta `C:/...`), `.git` ilegible, repo sin
  clonar, repo sin datos en el servidor. Más: repo recién inicializado sin commits
  (→ `CLON ILEGIBLE`, correcto: no se sabe) y carpeta con **espacio** en el nombre mapeada
  por `$RUTAS`.
- Los cuatro titulares de la sección probados con recuentos forzados.
- El hook completo ejecutado de punta a punta, con `$VISTO` y `$LEIDO` desviados a copias
  para no tocar el estado real.

### 6. El sueño ya corre en esta máquina — y montarlo destapó tres cosas

`scripts/sueno.sh` no tenía tarea programada aquí. Registrada como `bitacora-sueno`, a
diario a las 7:00. Y **comprobada mirando el artefacto**, no el estado de la tarea:
`LastTaskResult` 0 y el informe `~/.claude/bitacora-suenos/2026-09-06.md` escrito por el
Programador. Tarda 87 s a mano y 238 s lanzado por el Programador (prioridad de fondo).

Lo que apareció por el camino, y las tres cosas son fallos silenciosos:

1. **La tarea se registró y NO corría.** Estado «Listo», `LastTaskResult` 0, y en cada
   disparo se quedaba «En cola» sin ejecutarse. Causa:
   `New-ScheduledTaskSettingsSet` trae `DisallowStartIfOnBatteries=True` por defecto y esto
   es un portátil, que estaba con batería. Sin error, sin log, y con toda la pinta de estar
   montado. Arreglado con `-AllowStartIfOnBatteries -DontStopIfGoingOnBatteries`
   (y `-StartWhenAvailable`, para que un 7:00 con el equipo apagado no se pierda sin más).
2. **La cabecera del propio script mandaba sacar la ruta de bash con
   `(Get-Command bash).Source`.** En esta máquina eso devuelve
   `...\WindowsApps\bash.exe`, que es el **bash de WSL** (`x86_64-pc-linux-gnu`), no el de
   Git (`cygwin`). Bajo WSL `~/repos` no existe y la tarea no habría repasado nada. La
   cabecera ahora dice que se compruebe con `Test-Path`, mirando la ruta en vez de
   preguntándole al `PATH`.
3. **`$REPOS` era una cadena separada por espacios** y se recorría sin comillas en tres
   sitios. En `~/repos` hay una carpeta llamada `OpenCo Desing`: el bucle la partía en dos
   rutas inexistentes (`cd: .../OpenCo: No such file or directory` por stderr, que con
   `--silencioso` y de madrugada no lee nadie), ese repo se quedaba sin auditar y encima
   contaba doble en el total del cierre — decía 45 repos donde hay 44. Ahora es un array.
   De paso, `--help` dejaba de imprimir la cabecera entera porque usaba un rango de líneas
   fijo (`2,90p`) que caducó al crecer el texto; ahora se para donde se acaban los
   comentarios.

### 7. La auditoría encontró dos rojos en este mismo cambio, el mismo día

El `auditor` corrió sobre el diff sin mi contexto, y no dio el visto bueno. Tenía razón
en los dos casos, y los dos se comprobaron ejecutando el `awk` extraído del hook antes de
tocar nada:

- **ROJO — el SHA del servidor vacío salía «al día».** `if (est[n] == h || est[n] == m1 ||
  est[n] == m2)`. En casi cualquier repo `m2` (`refs/heads/master`) vale `""`; si `est[n]`
  llegaba vacío, `"" == ""` daba **ALDIA sin haber comparado nada**. La guarda de la línea
  de al lado protegía el lado LOCAL («no se pudo leer no es al día») y dejaba el del
  servidor abierto. **Es el mismo falso silencio que este cambio viene a matar, entrando
  por la otra puerta**, y estaba escrito el mismo día. Arreglado: `est[n] == ""` →
  `SIN DATOS`.
- **Y cómo llega un SHA vacío sin que nadie escriba nada mal:** el `ssh` lleva `timeout` y
  `|| true`, así que una lectura cortada a mitad de `estado.txt` deja la última línea sin
  su SHA — y era **indistinguible de una lectura completa**. Ahora el volcado termina en
  una marca `###FIN###` y, si no llega, se dice en la propia salida.
- **ROJO/ÁMBAR — las rutas con espacios se cortaban al imprimirlas.** El `awk` emitía
  `PENDIENTE <nombre> <ruta>` separando por espacio y el de fuera leía `$3`:
  `/c/Users/Oscar/repos/OpenCo Desing` salía como `/c/Users/Oscar/repos/OpenCo`, **justo en
  el renglón que le dice al agente «git -C \<ruta\> status -sb»**. Es exactamente el mismo
  bug que esta sesión arreglaba en `sueno.sh`, vivo en el fichero de al lado y sin verlo.
  Ahora el separador es TAB y los consumidores usan `awk -F'\t'`.

Lo demás que entró de esa pasada: los topes de las listas bajan a 12/12/6 y los tres dicen
cuántos dejan fuera (la sección 0 va la primera y el recorte global se come la cola, así
que crecer aquí lo paga el final del sobre); el fallo del `awk` deja de publicarse bajo el
titular «se agotó el presupuesto» —que mandaba a mirar el cronómetro cuando el problema no
era el reloj— y tiene su propio bloque; y **`VISTO_ANTES` se borra**: copiaba un fichero en
cada arranque para nadie desde que la sección 1 pasó a usar `$LEIDO` el 28-ago.

### 8. Y el banco que faltaba, que es la parte que no caduca

El auditor señaló lo evidente en cuanto lo dijo: la sección 0 es ahora **una función pura**
—entran líneas `E`/`R`/`L` y los ficheros del `.git`, sale un estado por repo— y era lo
único del arranque sin banco, en un repo que ya tiene tres. Y los dos rojos salieron con
esa misma técnica, en dos comandos.

`scripts/probar-indice-clon.sh`, **22 casos**, con el patrón que ya usaba
`probar-1d-deriva.sh`: **extrae el `awk` EN VIVO del hook**, así que prueba la versión que
haya, no una copia que se quedó pegada. Cubre al día, por detrás, `packed-refs`, rama de
trabajo con `main` en la punta (el caso ECC), HEAD desprendido, **fetch sin merge** (que
NO puede dar «al día»), worktree, `.git` ilegible, repo sin commits, sin clonar, sin datos,
**SHA vacío** (el rojo), `$RUTAS` con espacios, comentarios en `repos.txt`, el contrato del
separador TAB, y el coste con 60 repos.

Y se comprobó que **muerde**: deshaciendo el arreglo del SHA vacío en una copia del hook
fallan 2 casos, y volviendo el separador a espacio fallan 5.

### 9. Queda abierto (no tocado en esta sesión)

- **EL PRIMERO DE TODOS: `estado.txt` guarda el último push SEA DE LA RAMA QUE SEA.**
  `servidor/receptor-webhook.py` lee `datos["after"]` y **nunca** `datos["ref"]`
  (comprobado). O sea que un push a una rama de trabajo pisa el SHA del repo igual que uno
  a `main`, y entonces el índice puede decir «al día» con `main` por detrás (si tu HEAD
  está en esa rama), o marcar un PENDIENTE que **ningún `git pull` apaga** hasta que
  alguien empuje otra cosa. Lo segundo es peor de lo que parece: el diseño nuevo, a
  propósito, ya no consume el aviso — y un renglón que no se puede apagar enseña a no leer
  la lista. Arreglo propuesto: que el receptor guarde el ref en una 4.ª columna
  (`nombre TAB sha TAB fecha TAB ref`, al final para no romper `$3`) y que el `awk` compare
  contra ese ref; o, como mínimo, ignorar los pushes cuyo ref no sea
  `refs/heads/{main,master}`. **Toca el servidor y hay que desplegarlo: sesión propia.**
- **El sobre se está pasando de `MAX_CHARS_TOTAL`** y el recorte corta por el FINAL, que es
  donde va el aviso de «esta lectura va incompleta» — o sea que lo primero que se pierde es
  el aviso de que se ha perdido algo. Hoy el que lo empuja es esta misma entrada: la
  sección 1 tiene un suelo que enseña la entrada más reciente aunque pase de
  `REPO_MAX_CHARS`. La sección 0 ya va acotada; lo que falta es reservarle sitio al bloque
  degradado, o ponerlo al principio.
- **Los nombres de repo entran en el sobre sin pasar por `sanear_delimitadores()`.** Es la
  única puerta sin ese cerrojo. Hoy no hay superficie —`repos.txt` es de root en el
  servidor y los nombres de GitHub no traen delimitadores— pero cierra con un `sed`.
- **El aviso de configuración da un falso positivo.** El arranque dice que falta
  `BITACORA_SUENO_ESTADO` en `bitacora.conf` «con valor DISTINTO al default del código».
  No es distinto: el código pone `${BITACORA_SUENO_ESTADO:-$SUENOS/propuestas.tsv}` y el
  `.example` pone esa misma ruta ya expandida. El comparador no expande `$SUENOS`.
- **Una sesión sin anotar** del 01/09 (`90648a71`, 45 turnos), con borrador mecánico ya
  escrito en `~/.claude/bitacora-borradores/`. No se reconoce desde aquí.
- **Fundir `~/.claude/CLAUDE.md` (472 líneas) con `bitacora-flota/config/CLAUDE.md` (280)**,
  divergidos en las dos direcciones. Al canónico le faltan cinco secciones que solo tiene
  el PC Nuevo, incluida «Lee el mensaje entero antes de ejecutar nada». Trabajo de otra
  sesión, a mano y con el diff delante.
### La lección

Es la de siempre en este repo, con dos vueltas más. La primera: **cuando lo que quieres
saber es un estado, no lo derives de un histórico de avisos.** Míralo. El histórico
contesta «¿te lo dije?», que no es la pregunta; y un aviso que se apaga solo sin que nadie
haya arreglado nada no es un aviso, es un fallo silencioso con buena presentación.

La segunda la puso la auditoría, y escuece más: **el arreglo traía dentro el mismo fallo
que venía a matar.** Comparar contra un vacío es comparar contra nada y llamarlo «al día»,
igual que comparar contra el marcador era comprobar «¿te lo dije?» y llamarlo «sin
movimiento». Escrito el mismo día, por quien acababa de escribir tres párrafos sobre
justamente eso. Por eso el revisor llega sin contexto y por eso ahora hay un banco: el
razonamiento correcto sobre el fallo no protege de volver a cometerlo.

## 2026-09-06 — [PC viejo] Los dos repos mudos ya no lo están, y al comprobarlo apareció que llevaban semanas sin estarlo: existe una GitHub App que nadie había anotado

Madrugada del 6, continuación directa de la sesión del 5. Cierra el cabo suelto que dejó
escrito `lizar-puente/BITACORA.md` en su entrada del 05/09 (pasos 0.3 y 0.4 de la
auditoría del 04/09, apartado 11 de `agentes-lizar/docs/auditoria-lizar-2026-09-04.md`).

### 1. Los dos webhooks que faltaban, creados y verificados contra GitHub

`bash scripts/sincronizar-webhooks.sh` sin `--revisar`. Comprobado **en `gh api`, no en
el resumen del script**, que es justamente lo que falló ayer:

- `lizar-puente` → hook `675076369`
- `lizar-cuentas-claras` → hook `675076408`

Los dos a `https://n8n.lizaraia.com/gh-bitacora/`, `active=true`, evento `push`,
`content_type=json`, con secreto. Un `--revisar` posterior recorre la cuenta entera y
dice `les falta: 0 | ya avisan: 42 | archivados (no aplica): 2`.

### 2. El resumen que decía «creados» sin haber creado nada

El defecto que hizo falsa la comprobación de ayer: en `--revisar` el contador de repos
detectados era **el mismo** que el de creados, así que la línea final informaba
`creados: 2` con los dos webhooks todavía sin existir. Un modo que existe *para
comprobar* terminaba dando una confirmación falsa.

Arreglado con dos contadores separados —`FALTAN` cuenta lo detectado, `CREADOS` solo lo
creado de verdad— y un resumen que se etiqueta según el modo. En `--revisar` ahora sale
`les falta: N` y una segunda línea que dice explícitamente que no se ha creado nada.
Probada la rama con valores distintos de cero: el caso de ayer imprimiría `les falta: 2`.

### 3. `repos.txt`: 41 → 42, y ahora coincide exactamente con la cuenta

`lizar-cuentas-claras` (agente n.º 24, creado por el PC Nuevo el 04/09) no estaba en
`/opt/bitacora/repos.txt`. Insertado en su sitio alfabético, línea 32, entre
`lizar-crmsync` y `lizar-demora`. Copia previa en `/opt/bitacora/repos.txt.bak-20260906`.

Verificado después, y no solo la línea: orden alfabético completo contra `LC_ALL=C sort`
(idéntico), sin duplicados, y **`comm` en las dos direcciones contra los 42 no archivados
de la cuenta: 42 = 42, ningún sobrante ni por un lado ni por el otro**.

### 4. Lo que apareció al verificar: la premisa de ayer era falsa, y hay una GitHub App

Antes de dar por cerrado, se miró `estado.txt` esperando encontrar a los dos repos sin
fila —los webhooks solo avisan de pushes futuros, así que un repo recién enganchado sale
en el índice como «SIN DATOS TODAVÍA» hasta el siguiente push, y para eso existe
`scripts/sembrar-estado.sh`. **No hacía falta sembrar: los dos ya tenían fila.** Y no una
fila sembrada, sino una **real**, sin la marca de 4.ª columna y con la hora exacta de su
push:

```
lizar-cuentas-claras  c24262ba…  2026-09-04T19:35:15+00:00
lizar-puente          0dda738f…  2026-09-05T16:49:09+00:00
```

Los SHA coinciden con la punta actual de cada repo. El journal del receptor tiene las tres
entregas (`OK lizar-cuentas-claras`, y las dos de `lizar-puente`, incluida la del commit
inicial `dce7af9`), a la hora del push. Y `receptor-webhook.py` **solo** tiene una entrada:
un POST con `X-Hub-Signature-256` válida y `X-GitHub-Event`. Ni los hooks del cliente ni
`anotar.sh` ni `bitacora-hook.sh` mandan nada ahí; no hay ningún flujo `gh-bitacora` en
n8n (el endpoint lo sirve el proxy directo al receptor).

O sea: **GitHub estaba entregando pushes firmados de dos repos que no tenían webhook**.
La explicación estaba en `github.com/settings/installations`: hay una **GitHub App
instalada en la cuenta, `lizar-bitacora-avisos`**. Es exactamente «el arreglo de verdad»
que la cabecera de `sincronizar-webhooks.sh` decía que no existía. Cabecera corregida.

**Qué cambia esto.**

- La frase de ayer «con la línea en `repos.txt` y sin webhook, este repo saldría en el
  índice como un "sin datos" permanente» **era falsa**. Estaba razonada, era coherente con
  lo que decía el código, y aun así los dos repos llevaban avisando desde su primer push.
- Los webhooks del punto 1 no sobran, pero son **un segundo aviso del mismo push**, no lo
  que sostiene el arranque. Es inofensivo: el receptor reescribe la misma fila con el
  mismo SHA.
- **Confirmado por Oscar el 06/09, y con esto no queda nada abierto:** la App está en
  **«All repositories»**. Cubre sola los repos que se creen en el futuro, así que
  `sincronizar-webhooks.sh` deja de ser lo que engancha un repo nuevo: pasa a red de
  seguridad —el segundo camino si algún día se desinstala la App— y a auditoría con
  `--revisar`. Efecto colateral asumido: cada push llega ahora **dos veces** al receptor,
  por la App y por el webhook del repo, que reescribe la misma fila con el mismo SHA. Se
  conservan los dos caminos a propósito: un aviso duplicado cuesta menos que un arranque
  mudo, y son fallos independientes.

**La lección, que es la de siempre en este repo:** el fallo no fue de razonamiento sino de
no mirar el artefacto. Bastaba abrir `estado.txt` —el sitio donde se ve el efecto— en vez
de deducirlo de `hooks` y de la cabecera de un script. Igual que el resumen del punto 2:
dos comprobaciones que se creyeron hechas leyendo un texto en vez del resultado.

## 2026-09-05 — [PC viejo] El auditor sí cabía: su coste eran PROCESOS, no trabajo. 29,6 s → 3,1 s en el peor repo

Resuelve la sección 6 de la entrada de abajo, que dejaba tres salidas abiertas y pedía
elegir una: **acelerar el auditor**, subir el presupuesto del hook, o detectar el
truncamiento. Se eligió la primera, y las otras dos no eran empate.

### 1. Por qué acelerar, y por qué las otras dos perdían

**Subir el presupuesto no existía como opción.** El plazo duro del hook son 45 s y la red
ya se come 10-20. Un auditor que quiere 29 s no cabe bajo *ningún* número que se pueda
poner en `BITACORA_PRESUPUESTO`: subirlo solo cambia quién lo mata — de `timeout 8`, que
deja salida parcial, a Claude Code, que **descarta la salida entera sin avisar**. Es
literalmente la avería del 28-ago. Y de paso haría esperar ese rato en cada arranque.

**Detectar el truncamiento no arregla nada por sí solo.** Convierte «faltan 6 deudas en
silencio» en «no hay auditoría en 5 de 9 repos». Es verdad en vez de mentira, que no es
poco, pero **la deuda sigue sin verse** y enseñarla es para lo que existe la pieza. Es la
guarda, no el arreglo.

**Acelerar ganaba porque el coste no era trabajo.** El dato que lo decidió estaba ya en la
entrada de abajo y no se había sacado la conclusión: el `awk` que hace el trabajo de verdad
tarda **0,42 s sobre 53 MB**. Todo lo demás eran procesos.

### 2. El perfil, que es lo que convirtió la sospecha en decisión

Perfilado por fases antes de tocar nada:

| fase | bitacora-project | lizar-informes |
|---|---|---|
| bloque «sesiones de fuera» | 1,05 s | 0,75 s |
| pasada 1 (recoger) | 3,67 s | 4,65 s |
| pasada 2 (juzgar) | 5,85 s | 7,12 s |
| **total** | **11,3 s** | **13,2 s** |

Las dos pasadas lanzaban **cinco procesos por sesión**: dos `date -d` en la primera, y en
la segunda un `date -d` más dos `date -u -d` más un `git log --since --until | wc -l`.
Medido aquí: `date -d` cuesta **90 ms** y `git log | wc -l` **219 ms** → ~0,7 s por sesión.
Con 14-15 sesiones, eso es **~10 s de los 11,3 en convertir fechas**.

Es la lección de la propia cabecera del script —«un proceso por carpeta, no por fichero»—
aplicada a los ficheros y **no a las sesiones**. El mismo fallo, un piso más arriba.

### 3. Qué se quitó, y la dependencia nueva que eso mete

- **Las fechas se convierten dentro del `awk` que ya está leyendo la línea**: `mktime()`
  con el flag UTC para los epochs (las marcas del transcript llevan `Z`) y `strftime()`
  para la fecha legible en hora local. Cero `date` por sesión.
- **Los commits de la bitácora se traen UNA vez**, con un solo `git log --format=%ct`
  sobre el tramo más ancho que cualquier ventana puede alcanzar, y se cuentan en
  aritmética de bash. `--since/--until` filtra por fecha de *committer* y `%ct` es esa
  misma fecha, así que el conjunto contado es idéntico.
- Se van con ellos el `wc -l` y el `printf | tr -dc` que limpiaba su salida.

Eso mete una dependencia que antes no había: `mktime`/`strftime` son de gawk, y el flag
UTC es de gawk 4.2 en adelante. **Se comprueba, no se supone**, porque los dos modos de
fallo son mudos: un awk sin `mktime` aborta el programa y la pasada devuelve cero líneas
—que se lee igual que «no hay sesiones que juzgar»—, y uno que acepte el flag y lo ignore
da epochs corridos las dos horas del huso, lo bastante para sacar de la ventana sesiones
que están dentro. La prueba compara contra un número concreto (`2026-01-02T03:04:05Z` =
1767323045), así que caza los dos. Cuesta un proceso, **una vez**, y da el tercer estado
en vez de un silencio.

### 4. El banco mide PROCESOS, no segundos

`scripts/probar-coste-auditor.sh`, nuevo. Un banco que dijera «tiene que tardar menos de X
segundos» mediría la máquina, no el código: el mismo `lizar-informes` marcó 36 s con la
caché fría y 29,6 con ella caliente, y en el PC Nuevo dará otra cosa. Un número así se
pone en verde bajando el umbral.

Así que fija **la causa**: pone en el `PATH` un `date` y un `git` que apuntan cada
invocación antes de ceder el sitio al binario de verdad, corre el auditor sobre **3 y
sobre 15 sesiones**, y exige que el número **no crezca**. Visto fallar antes del arreglo,
y el fallo dice el diagnóstico entero: *5 por sesión* de `date`, *1 por sesión* de `git`.

Y la otra mitad, que sin ella la primera no vale: **ocho casos que clavan el veredicto**
contra un fixture de respuestas conocidas, con una sesión puesta a **una hora** del borde
de la ventana de 14 días — cualquier deriva de huso la tira fuera y el banco lo canta — y
otro que compara la fecha impresa con la que da `date` de verdad. Acelerar cambiando dónde
se convierten las fechas puede mover un veredicto sin que nadie se entere; sin estos, el
banco de coste se pondría verde igual.

Usa git (crea un repo de mentira en un temporal), y por eso es fichero aparte: el banco de
atribución presume de no usarlo y esa promesa se mantiene.

### 5. El fallo que cometí escribiéndolo, que es del tipo que persigue este repo

Puse un comentario **dentro** del programa `awk`, y el comentario llevaba un apóstrofo
—citaba una orden como `'date -d @...'`—. El programa va entre **comillas simples del
shell**, así que ese apóstrofo cerró la cadena y awk recibió un programa truncado.

Lo que importa no es el descuido, es que **los dos guardias que había miraron para otro
lado**: `bash -n` dio el visto bueno (los apóstrofos se emparejan entre ellos, así que la
sintaxis del shell queda válida) y el `2>/dev/null` de esa misma línea se tragó la queja de
awk. El resultado fue **cero líneas**, que doce líneas más abajo se lee exactamente igual
que «Sin sesiones que juzgar en los últimos 14 días». El auditor entero mudo, con su
mensaje de normalidad. Lo cazó el banco, que es para lo que se escribió antes que el
código. Queda escrito en el propio sitio: **ningún comentario dentro del awk**.

### 6. CORRECCIÓN: la salida truncada NO era «parcial pero no vacía». Era vacía

La entrada de abajo —y la primera versión de ésta— decían que al matarlo el `timeout` el
auditor dejaba salida **parcial**, y que el hook la trataba como entera. **Medido hoy: es
falso.** El auditor viejo bajo `timeout 8`, llamado exactamente como lo llama el hook,
devuelve **cero líneas**; y también cero al redirigir a un fichero.

La razón es el buffer: stdout va **por bloques** cuando no es una terminal, la salida
entera del auditor son ~1,5 KB y el bloque son 4 KB, así que cuando lo matan **no ha
salido ni un byte**. El hook caía entonces en su rama `[ -z "$AUD" ]` y decía `saltado`.

**Lo verdadero y lo falso, separados:**

- **Verdadero**: esas deudas no se veían. El arranque no las enseñaba.
- **FALSO**: que se callara. Decía `saltado`, que es visible y correcto.

De dónde salió el error: se midió «0 SIN-ANOTAR con `timeout 8`» y se dedujo «salida
parcial» **sin comprobar que no estuviera vacía**. Es el mismo patrón que ya se corrigió
dos veces en este fichero: verificar el mecanismo y dar por buena la consecuencia sin
mirarla. Tercera vez, y las tres dentro de entradas que presumían de medir.

**No cambia la decisión de esta entrada** —el auditor tardaba 29,6 s y había que
acelerarlo igual— pero sí cambia por qué: no se estaba mintiendo, se estaba **callando el
resultado entero** en 5 de 9 repos.

### 7. Y aun así se puso la marca de fin, porque el caso existe

Con la premisa corregida, detectar el truncamiento ya no arregla un fallo vivo. Se hizo de
todas formas y por una razón medible: el silencio depende del **tamaño de la salida**. Un
repo con salida por encima del bloque de 4 KB —bastan unas 60 sesiones juzgadas— sí
soltaría media auditoría, y entonces el fallo silencioso sería real. Hoy no lo es por
accidente aritmético, no por diseño.

El auditor cierra con `--- fin de la auditoría (salida completa) ---` **en su última línea
y por todas sus puertas** (las seis salidas, incluidas las cortas: no es un repo git, no
hay bitácora, no hay transcripts). **No se usa un `trap EXIT`** a propósito: el trap
también se dispara cuando a uno lo matan, o sea que firmaría como completa justo la salida
que viene a delatar.

Los tres que leen al auditor, otra vez, y aquí duele por partida doble: el **hook** tiene
que EXIGIR la marca (si falta, enseña lo que llegó pero dice que está incompleto, en vez
de darlo por todo), y el **sueño** tiene que QUITARLA, porque su bloque `PENDIENTES` lee
hasta el final del texto y se le colaría como una pendiente más. Ahí se caía sola por un
filtro de `.jsonl`, y depender de eso es exactamente cómo dos piezas que leen lo mismo se
separan sin avisar: se quita explícita. Casos 12 a 15 del banco.

### 8. Lo que queda vivo, dicho y no fingido

- **El hook entero tarda 36,4 s** de extremo a extremo en este repo, contra un plazo duro
  de 45. La auditoría son 2,5 de esos 36: **el resto es red** (índice de 41 repos, `ssh`,
  la comprobación del `CLAUDE.md` canónico). Es un problema distinto y más gordo que el que
  se acaba de arreglar.
- Sigue vivo lo de la sección 7 de la entrada de abajo (sesiones que cruzan entre carpetas
  normales).

### 9. EL BUCLE DE LA MEDICIÓN DE COSTE ESTABA ABIERTO. Cerrado

Lo destapó una pregunta de Oscar —*«¿dónde voy a ver yo los resultados de esto que mide el
precio?»*— y la respuesta era: **en ningún sitio**. `coste-sesiones.py` calcula el gasto
real de cada sesión y **no lo leía nadie**: no hay dashboard ni HTML en el repo, su único
consumidor era `sueno.sh`, y `sueno.sh` no está enganchado a nada — ni a los hooks de
`settings.json` ni a una tarea programada de Windows. Comprobado, no supuesto.

Mientras tanto, **el aviso que recomienda cortar decidía a ciegas**: `200000` y `400000`
fijos en el código, y ni una palabra del dinero. Se medía para nadie justo al lado del
único sitio donde el dato sirve.

**Yo lo había llamado «no es un cabo suelto, es una función nueva», y era falso.** El
argumento de Oscar es el correcto y es de lógica pura: algo que se construye con un único
consumidor evidente y no se conecta **no está terminado**, por mucho que no rompa nada.
Llamarlo «función nueva» era una forma de dejarlo enterrado con permiso.

**Qué se enganchó, y dónde va la línea:**

- `coste-sesiones.py` gana `--sesion ID` (lee **un** fichero en vez de barrer los 286 MB de
  `~/.claude/projects`) y `--cifra` (imprime solo el número, para que lo consuma un script).
- El aviso lo llama **detrás de la marca de escalón**, no arriba: ese hook corre en CADA
  mensaje, y arrancar Python en todos sería pagar el peaje siempre para enseñarlo una vez.
  Así se ejecuta **como mucho dos veces por sesión**. Medido: 1,9 s cuando avisa, y el
  camino normal sigue sin lanzar Python.
- **El umbral no se toca.** Está calibrado sobre 1.154 turnos reales (31-ago) y sigue
  siendo lo que dispara. Lo que se añade es el número que justifica la decisión: «205k
  tokens» no le dice nada a nadie; «van 8,09 $ en esta sesión» sí.
- **Si el coste no se puede saber, no se inventa**: con un modelo sin tarifa el script
  devuelve 1 y no imprime, y el aviso sale sin la frase del dinero en vez de con un cero
  que se leería «gratis». Es el tercer estado del auditor, aplicado aquí.

### 10. Y el sueño tampoco estaba sin tarea: estaba sin DESTINATARIO

Preguntado por Oscar acto seguido: *«lo que hace el sueño no está orientado a una tarea, o
la tarea era hacer el HTML y como no lo hace, está sin tarea»*. **Comprobado, y no.** El
dashboard nunca fue trabajo del sueño: es una cosa aparte, **descartada a propósito** y ya
escrita en este fichero («la página se monta el día que se eche de menos, no antes»).

El sueño hace su trabajo y lo hace bien: ha corrido dos veces y el informe del 5-sep trae
**8 propuestas reales**, con la cuenta de días que lleva repitiéndose cada una — entre
ellas una sesión de **1.323 turnos** de `agentes-lizar` sin anotar desde el 25-ago, por
segundo día. Lo que no tenía es **a quién entregárselo**: escribía el fichero y no lo abría
nadie.

**Tercera vez el mismo día con el mismo fallo.** El auditor ya lo tenía resuelto, el
contable se enganchó esta noche, y esto era lo que quedaba. El arranque inyecta ahora **una
línea** con la ruta y el número de propuestas — nunca el contenido, y eso no es tacañería:
está medido en la entrada del contable que inyectar ~300 tokens por prompt en una sesión de
200 turnos sale del orden de **3 $ por sesión**, más que el gasto que vigila. Mismo patrón
que el borrador mecánico: se da el camino, lo abre quien vaya a decidir. Y si el informe
más nuevo tiene más de dos días **no se nombra**, porque un puntero a un informe viejo se
lee como si fuera de hoy.

### 11. CORRECCIÓN sobre el umbral: no estaba congelado, y lo dije sin mirar

Escribí más arriba que el umbral de 200.000 estaba «congelado porque `calibrar-umbral.py`
hay que ejecutarlo a mano». **Falso, y comprobado después:** ese script **no calcula los
200.000**. Lo que hace es justificar que la métrica sea *tokens* y no *megabytes*, y su
único umbral configurable es el viejo de 2 MB, ya retirado. Los 200.000 salen del análisis
económico del 31-ago, que vive en el `CLAUDE.md`.

Ejecutado hoy sobre las sesiones que hay en disco: **rho(bytes, tokens) = 0,927**, el mismo
que el 29-ago. La conclusión aguanta y no había nada que descongelar. Dos correcciones en
la misma entrada por el mismo motivo — nombrar una consecuencia sin abrir el fichero.

**Lo único que de verdad queda abierto**: `sueno.sh` no lo lanza nadie a diario. No es un
olvido de diseño —su cabecera dice explícitamente que NO debe ir a un hook, porque su
salida en cada arranque se pagaría en cada turno— sino que falta crear la tarea en el
Programador de tareas de Windows, que es cosa del humano y está documentada en la propia
cabecera del script.

### Comprobado

- **Los 19 repos con bitácora, antes y después: salida BYTE A BYTE idéntica** en los 19.
  Es la comprobación que importa, porque lo que se ha tocado es cómo se calculan las
  fechas que deciden la deuda.
- Los tres bancos: **coste 11 ok** (nuevo, visto fallar por 3 casos), **atribución 37 ok**,
  **`1d` 23 ok**. Sintaxis de los cuatro ficheros.
- **Los 9 repos grandes, antes → después**: `lizar-informes` 29,6 → **3,1** (9,4x),
  `bitacora-project` 11,4 → 2,5, `kangurea-web` 9,2 → 2,8, `lizar-correo` 7,3 → 2,2,
  `lizar-flota` 6,3 → 2,3, `bitacora-flota` 3,1 → 2,1, `agentes-lizar` 3,7 → 2,5,
  `lizar-panel` 2,7 → 2,0, `lizar-asistente-aula` 1,6 → 1,7 (el único que no gana: no tenía
  nada que ganar, y paga los ~80 ms de la comprobación de awk).
- **Bajo el `timeout 8` del hook, que era el problema**: `lizar-informes` pasa de **0
  SIN-ANOTAR a 2**, que son los que la ejecución completa encuentra. Los cuatro repos
  probados dan ahora lo mismo truncados que enteros.
- **Hook de verdad, extremo a extremo**: corre entero, inyecta la auditoría, y ya no dice
  `saltado`.
- Los ficheros se editaron **con la herramienta de edición y no por heredoc**, por lo de
  las barras invertidas comidas; el apóstrofo del punto 5 lo cazó el banco, no la vista.
- **Marca de fin**: banco de coste **15 ok** (3 casos nuevos), atribución 37, `1d` 23.
  Comprobado que la salida entera la lleva y que las salidas cortas también, y que el
  auditor viejo bajo `timeout 8` da **0 líneas** — que es lo que destapó la corrección del
  punto 6.
- **Enganche del coste**: comprobado el aviso de verdad, con y sin escalón. Con aviso sale
  «van 8.09 $ gastados en ella» y tarda 1,9 s; sin aviso, 0,96 s y **no arranca Python**.
  `coste-sesiones.py --resumen` sigue dando lo de siempre (hoy: 18 sesiones, 127,85 $, de
  los que 66,97 $ —el 52 %— son releer contexto ya enviado).
- **Regla cambiada en el `CLAUDE.md` local** a petición de Oscar: el mensaje de arranque
  solo se da **si queda algo que hacer**; si no queda, se dice que ha terminado y no se
  manda abrir otro chat. Y lo pendiente, por pequeño que sea, se acaba en la sesión que lo
  empezó. El canónico de `bitacora-flota` no se toca desde aquí (un chat por repo) y ya
  venía divergido; el hook lo avisa en cada arranque.

## 2026-09-05 — [PC viejo] Las sesiones que no son de un solo repo se DECLARAN, no se reparten. Y midiendo el coste apareció algo peor: el auditor no cabe en el presupuesto del hook

Cierra el "LO GORDO" de la entrada de abajo: qué hace el auditor con las 7 sesiones de
`C--` y `C--Users-Oscar` que trabajaron dentro de repos con bitácora y eran invisibles.

### 1. La decisión: el tercer estado, y no por gusto

**Se declaran, no se reparten.** La razón de peso no es estética: **el auditor no puede
saber**. Su prueba de ANOTADA es *"hay un commit que toca ESTA bitácora en la ventana"*, y
eso **no distingue "anotó donde tocaba" de "no anotó"**. Una sesión que recorrió seis
repos y dejó UNA entrada correcta saldría ANOTADA en uno y SIN-ANOTAR en los otros cinco:
deuda falsa a razón de cinco por sesión. La deuda falsa se deja de leer, y a partir de ahí
la deuda de verdad también es silenciosa — el fallo de siempre, alcanzado por el lado
ruidoso. *"No lo sé"* es aquí la respuesta **verdadera**, no la cómoda.

### 2. Lo que midió el reparto, antes de descartarlo

Medí turnos por `cwd` dentro de cada sesión, y el reparto se cae solo: **en las 7, la
mayoría de los turnos no está en ningún repo** (268 de 328, 88 de 264, 99 de 194, 49 de
59, 64 de 77). Son sesiones abiertas en la raíz o en el home que pasan por los repos.

Y las colas por repo son minúsculas: la sesión de 230 turnos pisó `lizar-asistente-aula`
**un turno** y `AlcoholTax-IA` **dos**. Repartir cobraría seis entradas por eso.

Sumado a que son, por construcción, las que incumplen «un chat por repo» del `CLAUDE.md`:
el remedio de una sesión que tocó seis repos no son seis entradas, es no haberla tenido
así. Un auditor que exigiera las seis convertiría el incumplimiento en rutina.

### 3. Dónde busca, y el truco que evita un cuarto sitio con la transformación

En las **carpetas ANCESTRO**: las de los directorios que contienen al repo (`C--`,
`C--Users-Oscar`, `C--Users-Oscar-repos`). Prueba léxica sobre la misma ruta; no necesita
la lista de repos de la máquina y da igual respuesta en las dos.

**El patrón del ancestro no se calcula: se recorta.** La transformación cambia un carácter
por otro, o sea que **conserva la longitud**, así que el patrón de un directorio que
contiene a éste es el prefijo de `$patron` con tantos caracteres como su ruta
(`C:/Users/Oscar/repos` son 20 → `C--Users-Oscar-repos`; `C:/` son 3 → `C--`). No es un
atajo: es que aquí **no hay una segunda traducción que pueda separarse** de la primera. El
caso 11 vigila que tres sitios no diverjan; éste lo evita por construcción.

El umbral para nombrarlas es el `UMBRAL_TURNOS` que ya existía. Su significado —«por
debajo de esto no hay nada que anotar»— es exactamente la pregunta, y ya está calibrado.

### 4. Los tres sitios, otra vez, pero un piso más arriba

El caso 11 comprueba que los tres calculen igual **el patrón**. Faltaba lo de encima: el
auditor puede **decir algo nuevo** y los dos que le leen seguir sin enterarse — el hook
filtraba por `^SIN-ANOTAR ` y el sueño por el bloque PENDIENTES. Dicho y no oído es peor
que no dicho, porque parece cubierto. **Caso 16**, visto fallar, que exige el marcador en
los tres.

En el sueño hay además una trampa concreta: estas sesiones **no pueden ir por PENDIENTES**
aunque quisieran, porque `duena_de` no reconoce la carpeta `C--` y las tiraría **en
silencio**. Salen por `dudoso`.

### 5. Se imprime TARDE, y eso resultó no ser cosmética

El hook corre el auditor con `timeout 8`. Puesto arriba, el bloque nuevo **desplazaba a la
deuda** cuando el auditor no termina. Va al final, con la deuda por delante.

### 6. LO QUE APARECIÓ AL MEDIR EL COSTE, y no se arregla aquí

**El auditor no cabe en el presupuesto del hook, y lleva tiempo sin caber.** Medido hoy en
los 9 repos grandes: pasa de 8 s en **5 de ellos** (`lizar-informes` **36 s**,
`lizar-correo` 14,7, `lizar-flota` 14,5, `kangurea-web` 14,4, `bitacora-project` 8,7). La
cabecera del propio auditor dice «~3,8 s medidos»: **ese número está caducado**.

La consecuencia es la mala. Con `timeout 8` la salida sale **parcial pero no vacía**, y el
hook la trata como una auditoría entera:

| repo | SIN-ANOTAR completo | con `timeout 8` |
|---|---|---|
| `lizar-flota` | 2 | **0** |
| `kangurea-web` | 2 | **0** |
| `lizar-informes` | 2 | **0** |

Seis deudas reales que el arranque no enseña. A veces la salida sale vacía y entonces el
hook dice `saltado` (visible y correcto); a veces sale truncada y **calla**. Es la forma
exacta del fallo que persigue este repo, en la pieza que viene a impedirlo. **Necesita su
sesión**: no es un parche, es decidir si se acelera el auditor, se sube el presupuesto o
se detecta el truncamiento.

De paso, un dato de campo útil: en Git Bash de esta máquina **un `printf | sed` dentro de
`$(...)` cuesta ~610 ms**. La primera versión del bucle de ancestros hacía ocho: 5,5 s
ella sola. Por eso el recorte de la sección 3.

### 7. Y lo otro que queda vivo: pasa también en carpetas normales

Buscando si el agujero se limitaba a las carpetas ancestro, encontré que **no**: una sesión
de 142 turnos de `lizar-flota` pasó **29 turnos en `bitacora-flota`**. Está siendo juzgada
—contra `lizar-flota`— y esos 29 turnos son invisibles para `bitacora-flota`. Cubrirlo
obliga a leer los transcripts de las 24 carpetas en cada arranque, que es justo lo que la
sección 6 dice que no cabe. Queda **dicho, no fingido**.

### Comprobado

- Banco de atribución: **37 ok** (6 nuevos, los seis vistos fallar antes). Banco de la
  `1d`: **23 ok**. Sintaxis de los cuatro ficheros.
- **19 repos con bitácora, antes y después: 0 veredictos distintos**; 5 ganan el bloque
  nuevo (`bitacora-flota`, `bitacora-project`, `kangurea-web`, `lizar-flota`,
  `lizar-panel`).
- Coste añadido al auditor: **+1,2 s** (9,7 → 10,9 en este repo), tras quitar los ocho
  subprocesos.
- **Hook de verdad, extremo a extremo** en `bitacora-flota`: inyecta la sección con sus 3
  sesiones (51, 13 y 20 turnos), repartidas entre `C--` y `C--Users-Oscar`.
- El `cwd` se extrajo **sin barras invertidas en el filtro**, como avisaba la entrada de
  abajo. Y se confirmó por qué: la capa de la herramienta se come el `\\` **incluso dentro
  de un heredoc entre comillas** — verificado con `od`. El `awk` que decide construye la
  comilla y la barra con `sprintf("%c", ...)`: no hay ninguna que comerse.

## 2026-09-05 — [PC viejo] Los transcripts llevan dentro el `cwd`: la transformación de rutas deja de adivinarse, y la premisa de la tarea era falsa

Continúa la entrada de aquí abajo. Iba a ser un `sed` de un carácter y ha salido otra
cosa, porque **el método cambió**: cada `.jsonl` guarda el `cwd` que lo generó, así que la
correspondencia (carpeta de proyecto ↔ ruta real) **se lee, no se deduce del nombre**.
Leídos los 23 pares de esta máquina, tres conclusiones y una corrección.

### 1. La transformación real, medida

Claude Code manda a `-` también el **espacio** y el **punto**, no solo `:`, `/` y `\`:

```
C:\Users\Oscar\LIZAR AEO                        -> C--Users-Oscar-LIZAR-AEO
C:\Users\Oscar\repos\CSV Generator              -> C--Users-Oscar-repos-CSV-Generator
C:\Users\Oscar\repos\z-api Whatsapp             -> C--Users-Oscar-repos-z-api-Whatsapp
C:\Users\Oscar\Desktop\Kangurea MATERIAL WEB    -> c--Users-...-Kangurea-MATERIAL-WEB
...\agentes-lizar\.claude\worktrees\clever-...  -> ...-agentes-lizar--claude-worktrees-clever-...
```

El último par **explica el doble guion de los worktrees**, que ayer traté como un nombre
especial: no lo es, es `\` + `.`. No se generaliza a «todo lo no alfanumérico» porque de
`_`, `(` y `[` no hay ni un par observado.

### 2. CORRECCIÓN: lo que escribí ayer sobre `CSV Generator` era falso

Dije que el auditor «calcula `...-repos-CSV Generator` y sale `NO-SE-PUDO-COMPROBAR`».
El patrón sí lo comprobé; **la consecuencia no**. Comprobada hoy:

```
NO-APLICA: /c/Users/Oscar/repos/CSV Generator no está dentro de una copia de trabajo de git.
```

`CSV Generator` **no es un repo git y no tiene bitácora**, así que el auditor sale por la
primera puerta y nunca llega al patrón. El fallo del espacio era real pero **latente: cero
casos vivos**. Segunda vez en dos días que verifico el mecanismo y doy por buena la
consecuencia sin mirarla — y las dos veces dentro de una entrada que presumía de medir.

### 3. Lo que sí tenía consecuencia viva era el PUNTO

Hay **dos worktrees en disco** (`kangurea-web`, `lizar-informes`). Auditar desde dentro
de uno —lo que hace el hook si abres sesión ahí, porque `git rev-parse --show-toplevel`
devuelve la ruta del worktree, con `.claude` dentro— daba:

| | antes | después |
|---|---|---|
| `kangurea-web/.claude/worktrees/charming-chatelet-179416` | `NO-SE-PUDO-COMPROBAR` | `ANOTADA, 104t` |
| `lizar-informes/.claude/worktrees/strange-bohr-1dfebc` | `NO-SE-PUDO-COMPROBAR` | `ANOTADA, 170t` |

### 4. Y el arreglo destapó que había TRES sitios calculando el patrón

`auditar-sesiones.sh`, `sueno.sh` (para `duena_de`) y `sessionstart-leer.sh` (para
reconstruir la ruta del transcript actual en `compact`). Arreglar solo el auditor
**habría creado un fallo silencioso nuevo**: el sueño descartaría sin decir nada la deuda
de una carpeta que el auditor sí supo encontrar. Los tres sincronizados, y **caso 11 del
banco que compara los tres por texto** — visto fallar a propósito, dice qué dos versiones
hay. Es la protección que faltaba: el comentario del propio sueño ya avisaba de que dos
sitios calculando lo mismo se separan, y no había nada que lo impidiera.

### 5. LO GORDO, que NO se arregla aquí: la carpeta `C--`

Al leer los `cwd` aparece un agujero mucho mayor que el del espacio. Las carpetas `C--` y
`C--Users-Oscar` —sesiones abiertas en `C:\` o en el home— contienen **7 sesiones que
trabajaron dentro de repos con bitácora**, invisibles para el auditor y para el sueño:

```
6d2602f2  328t  29-ago  bitacora-flota bitacora-project lizar-flota
ad544252  264t  26-ago  bitacora-flota bitacora-project kangurea-web
f4cba7eb  230t  02-sep  AlcoholTax-IA bitacora-flota bitacora-project lizar-asistente-aula lizar-flota lizar-informes
da874417  194t  28-ago  lizar-correo lizar-flota lizar-panel
b1e213da   77t  02-sep  bitacora-flota
fb1c78cd   59t  04-sep  agentes-lizar
3d862cd1   14t  28-ago  agentes-lizar lizar-flota
```

**Ningún `sed` arregla esto**, porque el nombre de la carpeta es correcto: la sesión
empezó en `C:\`. Y rompe el modelo de raíz: hoy es *un transcript, un repo*, y aquí hay
una sesión que tocó **seis**. Son justo las sesiones que incumplen la regla «un chat por
repo» del `CLAUDE.md`, así que la pregunta de diseño no es cómo repartirlas, sino si el
auditor debe **decir que no puede juzgarlas** —tercer estado, que para eso está— en vez
de callarlas. Necesita su sesión y su decisión.

### 6. Y un fallo de método mío, que casi cuela

La primera medición de esto **dio cero**: «ninguna sesión de `C--` trabajó en un repo».
Falso. Mi filtro llevaba barras invertidas y la capa de `eval` de mi herramienta se las
comió, así que no casaba nada y devolvía una lista vacía. Lo pillé **solo porque
contradecía una medición agregada anterior**. Un filtro roto y un «no hay nada» se leen
igual — es la forma exacta del fallo que persigue este repo, cometido con la herramienta
de medir. Se rehízo con `tr '\134' '/'`, sin barras invertidas.

### Comprobado

Banco: **24 ok** (11 nuevos vistos fallar antes). Banco de la `1d`: **23 ok**. Los 20
repos con bitácora, antes y después: **cero cambios**. Sintaxis de los cuatro ficheros.

### Nota de campo

Durante la sesión apareció el repo `lizar-cuentas-claras` y commits de hace minutos en
`LIZAR-AIA-WEB`, `lizar-jarvis`, `lizar-panel` y `lizar-puente`: **había otra sesión
trabajando a la vez**. No tocó `bitacora-project`.


## 2026-09-05 — [PC viejo] El auditor deja de robar sesiones ajenas: solo acepta lo que reconoce, y dice en voz alta lo que descarta

Cierra el pendiente que dejaron abierto las dos entradas de abajo. `auditar-sesiones.sh`
buscaba las carpetas de transcripts por prefijo abierto —`<patron>` y `<patron>-*`— y,
cuando el nombre de un repo era prefijo del de otro, se llevaba las sesiones del vecino,
las juzgaba contra la `BITACORA.md` equivocada y cantaba deuda falsa.

### Primero el banco de pruebas, y verlo fallar

`scripts/probar-atribucion-transcripts.sh`, 18 casos. Se escribió **antes** de tocar el
auditor y se corrió contra el código sin arreglar: **6 ok, 10 fallos**, con la forma
exacta del defecto. Un banco que nunca se ha visto fallar no prueba nada; esta es la
lección del 3-sep, la que hizo que se commiteara el banco de la sección `1d`.

Extrae EN VIVO el bloque «Localizar los transcripts» del auditor real y lo ejecuta contra
un fixture de carpetas vacías, así que quien edite el bloque prueba su versión nueva sin
tocar el banco. Cero red, cero git, cero ficheros del usuario. El runner acepta que
`dirs` sea cadena o array a propósito: es lo que permitió correr el mismo banco contra
las dos versiones.

### La medición, rehecha en esta máquina

La entrada de abajo pedía rehacerla en el PC Nuevo antes de elegir. **Esta sesión es del
PC viejo otra vez** (`LAPTOP-8T7L4J9S`, git firma `Oscar`), así que **la medición del PC
Nuevo sigue pendiente** — y el arreglo está hecho de forma que eso ya no bloquee, ver
abajo. Lo medido hoy aquí, sobre 44 repos y 23 carpetas de transcripts:

- **Cero carpetas que sean subcarpeta real de un repo.** Confirmado por segunda vez.
- **4 carpetas de worktree**, no 2: `agentes-lizar` (dos), `kangurea-web` y
  `lizar-informes`. La entrada de abajo solo había visto las de `agentes-lizar`.
- **Una sola colisión de nombres**: `bitacora` sobre `bitacora-flota` y
  `bitacora-project`. Sin cambios respecto a ayer.

### Se elige la opción 1, y se le quita su único defecto

Acepta la **coincidencia exacta** más `<patron>--claude-worktrees-*`. La opción 2
—rechazar el sufijo que sea otro repo— se descarta por una razón que no estaba escrita
ayer: **depende de qué repos existan en la máquina**. Habría que pasarle al auditor una
lista que hoy no tiene, daría respuestas distintas en cada PC, y **volvería a absorber
las sesiones ajenas justo cuando el repo hermano no está clonado aquí** — que es el caso
en el que nadie lo notaría.

La objeción seria a la opción 1 era que, si alguna máquina sí tuviera sesiones en una
subcarpeta, quedarían fuera **en silencio**. Se responde no callándose: lo que casa por
prefijo y no se reconoce **se nombra en la salida**, con qué sí se reconoce y qué
significa. Eso convierte la medición pendiente del PC Nuevo en un aviso automático en su
primer arranque, en vez de en un requisito previo.

```
NOTA: descarto 2 carpeta(s) que empiezan por el patrón de este repo pero no son suyas:
  C--Users-Oscar-repos-bitacora-flota
  C--Users-Oscar-repos-bitacora-project
  Se reconocen la coincidencia exacta y los worktrees (...).
  Si alguna de éstas fuera de verdad este repo, sus sesiones NO se están juzgando.
```

Y al revés: **cuando no se descarta nada, ni una línea**. El auditor corre en cada
arranque de las dos máquinas; una nota que sale siempre deja de leerse. Dos casos del
banco (`6a`, `6b`) existen solo para clavar ese silencio.

### Medido, antes y después

- `~/repos/bitacora`: **8 SIN-ANOTAR → 0**. Dos de esas ocho (`8b6fd5e8`, `39bdc93d`) son
  exactamente las sesiones que `bitacora-project` da por **ANOTADA** en la misma pasada:
  la prueba de que las juzgaba contra la bitácora que no era.
- `bitacora-project` y `agentes-lizar` (con sus dos worktrees): salida idéntica a antes.
- Banco de la `1d`: sigue en **23 ok, 0 fallos**. Auditor en el repo más cargado
  (`videoanalisis`, 38 transcripts): **0,79 s**, dentro del presupuesto de la cabecera.
- Los tres consumidores de la salida siguen leyendo bien: el hook filtra `^SIN-ANOTAR ` y
  extrae rutas de `PENDIENTES DE ANOTAR:`; la `NOTA` va arriba y no casa con ninguno de
  los dos patrones. Comprobado ejecutando los mismos `grep`/`sed` del hook.

### De paso: `dirs` pasa de cadena a array

Estaba en un `for` sin comillas, así que una ruta con espacio se partía en dos rutas
rotas. No es teórico: **`~/repos/CSV Generator` existe**.

### PENDIENTE que destapa la medición y NO se arregla aquí

**El auditor no encuentra los transcripts de un repo cuyo nombre lleva espacios.** Claude
Code nombra la carpeta `C--Users-Oscar-repos-CSV-Generator` (espacio → guion), pero el
`sed` del auditor solo transforma `:`, `/` y `\`, así que calcula
`C--Users-Oscar-repos-CSV Generator` y sale `NO-SE-PUDO-COMPROBAR`. Es un fallo distinto,
vivo hoy en esta máquina en un repo de 44. **No se toca sin medir antes qué hace Claude
Code con el resto de caracteres raros**: cambiar el `sed` a ojo arriesga los 11 repos que
hoy sí casan, y eso es cambiar un fallo ruidoso por uno silencioso.

### Y el comentario de `sueno.sh`, reescrito

Decía «no se toca el auditor […] queda anotado como pendiente», que ya es falso. **El
filtro `duena_de` se queda igualmente**, como segunda línea y no como el arreglo: el sueño
invoca al auditor que encuentre en el disco, que puede ser una copia vieja de otra máquina
o del servidor de flota. Allí sale gratis porque la lista de repos ya está delante — que
es justo lo que al auditor le falta.


## 2026-09-05 — [PC viejo] Corrección: el «caso monorepo» que justifica el prefijo del auditor NO existe en esta máquina, y el radio del fallo es un solo repo

Corrige la entrada de ayer, «El sueño». El fallo descrito ahí es real y sigue siéndolo;
lo que estaba mal es **la premisa con la que lo expliqué**, y eso cambia el arreglo.

### Lo que escribí sin comprobar

> El auditor busca las carpetas de transcripts por PREFIJO […] para cubrir las sesiones
> abiertas en una SUBCARPETA del repo, que es el caso monorepo de `agentes-lizar`.

Esa frase no la medí: **la copié del comentario que el propio `auditar-sesiones.sh` lleva
dentro**, y la di por buena porque estaba escrita en el código. Es exactamente el fallo
que persigue la regla «verificar antes de afirmar» del `CLAUDE.md` — dar por bueno un
comentario en vez de mirar el artefacto — cometido dentro de una entrada que presumía de
medirlo todo.

### Lo que hay de verdad en el disco (5-sep-2026, PC viejo)

- **Cero carpetas de transcripts que sean subcarpeta real de un repo.** Ninguna. El
  ejemplo del comentario (`C--Users-Oscar-repos-x-agentes-informes`) no existe.
- Lo único que casa por prefijo y **debe** seguir casando son los **worktrees de
  Claude**: `C--Users-Oscar-repos-agentes-lizar--claude-worktrees-clever-cannon-668c9a` y
  `...--claude-worktrees-interesting-panini-7b5967`. Un worktree es el mismo repo y la
  misma `BITACORA.md`, así que atribuirle sus sesiones al repo principal es correcto.
- **El radio del fallo es UN repo de 41.** Comparados todos los nombres de `~/repos`, el
  único que es prefijo estricto de otro es `bitacora`, que se lleva las sesiones de
  `bitacora-flota` y `bitacora-project`. No hay más colisiones.

### Qué cambia para el arreglo pendiente

El comodín `"$patron"-*` no está sosteniendo un caso general de monorepo: está sosteniendo
un caso concreto y con nombre propio, `--claude-worktrees-*` (doble guion). El arreglo
puede ser mucho más estrecho de lo que dejé escrito ayer. Dos candidatos, y la elección
sigue siendo trabajo de la sesión que lo haga:

1. **Aceptar solo lo que se reconoce**: coincidencia exacta, más `"$patron"--claude-worktrees-*`.
   Estrecho, barato de probar y no depende de qué repos existan.
2. **Rechazar el sufijo que sea otro repo**: aceptar `"$patron"-*` salvo cuando el sufijo
   corresponda a un repo que existe. Más general, pero el auditor NO tiene delante la
   lista de repos (el sueño sí, y por eso allí fue fácil), así que habría que dársela.

**Y hay que rehacer la medición en el PC Nuevo antes de decidir**: el reparto de carpetas
puede no ser el mismo, y si allí sí hay sesiones abiertas en subcarpetas, la opción 1 las
dejaría fuera en silencio — que es la dirección mala.

### De paso: `agentes-lizar` está VIVO

Surgió porque se dio por hecho que era un repo muerto, de los que se sacaron los agentes.
Comprobado: **no está archivado** en GitHub, es privado, y su último commit es del
**4-sep-2026** («auditoría completa de LIZAR del 04/09, 5 rojos y 13 ámbar»), con
commits de las dos máquinas el 25 y el 31 de agosto. Lo que salió de ahí fueron los
agentes, a sus repos `lizar-*`; lo que queda —`docs/`, `legal/`, `panel/`, `supabase/`,
`tools/`, `transcriptor/`— sigue en uso. Sus dos carpetas sin rastrear (`panel/`,
`tools/escaner-aeo/`) son del 25 de agosto.

Se anota porque tratar como archivado un repo que no lo está es la trampa que ya describe
el `CLAUDE.md` al revés: alguien edita el que cree vivo y el cambio se queda huérfano.


## 2026-09-04 — [PC viejo] El sueño: `scripts/sueno.sh` repasa de noche los 41 repos y PROPONE, y al construirlo destapa un fallo del auditor

Segunda pieza del «motor agéntico» del vídeo, la que quedaba pendiente en la entrada de
aquí abajo. Hermano de `auditar-sesiones.sh`, con la misma doctrina llevada un paso más
allá: **el que sueña no ejecuta**.

### Por qué existe, y qué hace

El auditor responde a UNA pregunta (¿esta sesión anotó?) sobre UN repo, y lo hace en el
arranque, con 25 segundos de presupuesto. El sueño corre de noche, sin nadie esperando:
recorre **todos** los repos, cruza lo que ya saben las piezas sueltas y escribe una
lista de propuestas. Cuatro revisores:

1. **Deuda de bitácora en TODOS los repos.** El hook `Stop` retirado solo miraba el repo
   desde el que se abrió la sesión: avisaba de uno y callaba de los demás. Esto lo
   arregla por la vía bruta de recorrerlos todos.
2. **Sesiones que terminaron por encima del umbral duro de contexto.** Usa
   `BITACORA_CONTEXTO_URGENTE_TOKENS` —el MISMO umbral que avisa en cada prompt— a
   propósito: dos umbrales distintos para la misma pregunta se contradicen delante del
   humano, y entonces no se cree ninguno.
3. **Sesiones caras**, apoyado en `coste-sesiones.py` vía su JSON.
4. **Trabajo hecho y no subido.** Dos máquinas sobre los mismos repos.

**NO ES UN HOOK, y no debe serlo.** Mismo razonamiento que el contable: ejecutarlo
cuesta cero tokens, pero su salida inyectada en cada arranque se paga en cada turno
posterior. Va al Programador de tareas; lo que se lee es el fichero, en
`~/.claude/bitacora-suenos/AAAA-MM-DD.md`, fuera de todo árbol de trabajo de git.

**Y no arregla nada.** Un proceso que se arregla solo por la noche y deja escrito que lo
hizo es la avería del hook que moría por timeout —el que escribía su línea de éxito 22
segundos después de estar muerto— con más superficie. No anota, no commitea, no sube, no
borra. La única concesión es `--fetch`, opcional, lo único de todo el script que toca la
red, y ni siquiera entonces modifica el árbol de trabajo.

### Los umbrales están medidos, no elegidos a ojo

- **20 $ por sesión.** Sobre 84 sesiones de la última semana, marca 12 (el 14 %) que se
  llevan el **55 % del gasto**. A 30 $ baja al 42 % del gasto; a 10 $ salen 22 sesiones y
  deja de ser una lista que alguien mire.
- **400.000 tokens de contexto.** 6 de 95 sesiones de la semana (6 %), o sea ~1 al día.
  Accionable. No se inventa: es el umbral que ya usa el hook de contexto.
- **Coste de correrlo: entre 141 y 180 s con 41 repos** y 286 MB de transcripts (tres
  ejecuciones medidas). Es de noche y no hay nadie esperando; por eso el sueño puede
  permitirse lo que el hook de arranque no.

### Las propuestas se acuerdan de sí mismas

Cada propuesta lleva una clave estable y un estado local. Si mañana vuelve a salir, sale
numerada: «4º día que se propone, desde el 2026-09-01». **Una propuesta que lleva una
semana repitiéndose ya no es una propuesta: es un dato sobre el sistema** —o no se ve, o
no se puede hacer, o no importa—. Sin esa cuenta, un informe diario es indistinguible de
un informe diario que nadie lee. Las claves caducan a los 30 días sin repetirse.

**Fallo propio, encontrado probándolo:** en la primera versión, tres de las cuatro claves
llevaban la fecha dentro (`coste:2026-09-04`), así que ninguna podía repetirse nunca y el
contador estaba muerto de nacimiento. Lo que hay que recordar no es la sesión concreta
—ya pasó y no tiene arreglo— sino que **la situación** se repite.

### FALLO DESTAPADO EN `auditar-sesiones.sh` (no arreglado hoy, a propósito)

La primera ejecución propuso **reconstruir 7 sesiones «de `bitacora`» que eran de otros
dos repos**. La causa está en el auditor, no en el sueño:

> El auditor busca las carpetas de transcripts por PREFIJO —`C--Users-Oscar-repos-x` y
> `C--Users-Oscar-repos-x-*`— para cubrir las sesiones abiertas en una SUBCARPETA del
> repo, que es el caso monorepo de `agentes-lizar`. **El efecto colateral aparece cuando
> el nombre de un repo es prefijo del de otro:** preguntado por `~/repos/bitacora`,
> devuelve también las sesiones de `bitacora-flota` y `bitacora-project`, las juzga
> contra la bitácora equivocada y las declara SIN-ANOTAR.

Consecuencia real: en el arranque de `~/repos/bitacora` el auditor canta deuda falsa de
los otros dos repos. Y en la dirección contraria no tapa nada, porque cada repo se sigue
juzgando también con su propio patrón.

**Arreglado en el sueño, no en el auditor.** El sueño asigna cada transcript al repo cuyo
patrón case **más largo** —el más específico— y descarta el resto. No se toca
`auditar-sesiones.sh` porque corre en CADA arranque de las dos máquinas y una regresión
ahí las rompe las dos: es exactamente la lección del 3-sep, la que hizo que el banco de
pruebas de la sección `1d` se commiteara. El arreglo del auditor necesita su propio banco
de pruebas y su propia sesión. **Queda pendiente y anotado aquí, que es donde sobrevive.**

### La trampa de `python3` en Windows

El revisor de gasto salió `NO-SE-PUDO-COMPROBAR` en la primera ejecución sin que se
supiera por qué. Causa: **en esta máquina `python3` resuelve a
`C:\...\WindowsApps\python3`, el alias del Microsoft Store.** Existe, está en el PATH y
`command -v` lo da por bueno; al invocarlo escupe «no se encontró Python» y sale con 49.

La comprobación correcta no es que el nombre exista, es **ejecutarlo**: `"$cand" -c
'import sys'`. Barato y definitivo. Vale para cualquier script de este repo que busque un
intérprete.

### Lo que encontró en su primera pasada real

No es teórico: hay **deuda real** de sesiones sin anotar repartida por cinco repos
(`agentes-lizar`, `kangurea-web`, `lizar-asisteweb`, `lizar-flota`, `lizar-informes`),
una sesión que terminó en 400.627 tokens de contexto, cuatro sesiones por encima de 20 $
en tres días —306,24 $ en total, el 52 % en releer contexto ya enviado— y seis repos con
cambios sin commitear.

### DESCARTADO a propósito

- **Que se arregle solo.** Ver arriba: es la avería del hook muerto con más superficie.
- **Engancharlo a un hook.** Coste en tokens en cada turno, para algo que se lee una vez
  al día.
- **Red por defecto.** Sin `--fetch` no se sabe si el remoto va por delante, y se dice
  así en el propio informe en vez de dejar que la columna parezca un dato.
- **Comprobar repos de la cuenta sin clonar.** Necesita `gh` y credenciales; no es
  trabajo de un proceso nocturno desatendido.
- **Repetir el aviso de deriva del `CLAUDE.md`.** Ya lo canta el arranque (sección 1d).
  Dos voces sobre lo mismo se acaban contradiciendo.


## 2026-09-04 — [PC viejo] El «motor agéntico» del vídeo se implementa AQUÍ, y su primera pieza es el contable: `scripts/coste-sesiones.py`

Decisión de sitio y primera pieza construida, a partir del análisis del vídeo «Deja de
usar Claude Code sin un Motor Agéntico» de Benjamín Cordero (YouTube `_aD00IQTgdY`,
analizado en una carpeta de usar y tirar, sin repo).

### Dónde vive, y por qué aquí

No en un repo nuevo, ni en `bitacora-flota`, ni en la carpeta suelta `bitacora`. **En
`bitacora-project`**, por tres razones:

1. **El lector de `~/.claude/projects/*/*.jsonl` ya está escrito aquí** —
   `calibrar-umbral.py`, `auditar-sesiones.sh`, `borrador-leer-transcript.js`—. Duplicarlo
   en otro repo garantiza que los dos den números distintos y que nadie sepa cuál creer.
2. **El principio del vídeo —observar y proponer, nunca ejecutar— es la doctrina ya
   escrita** en la cabecera de `auditar-sesiones.sh`: «EL AUDITOR NO ES QUIEN ESCRIBE».
   No hay que importar una idea nueva; hay que aplicar la que ya está.
3. **La instalación en dos máquinas ya existe** (`bitacora.conf`, `INSTALAR.md`), y
   también el precedente de un componente que no es un hook (`servidor/receptor-webhook.py`).

### DESCARTADO a propósito

El **dashboard React+Vite**, el **grafo de memoria** y el **tour visual** del vídeo. El
propio autor admite que el odómetro le salió en una tarde y que el resto le llevó dos
semanas. Un servicio web que mantener vivo en dos máquinas es coste fijo a cambio de
estética. El agregador escupe JSON: **la página se monta el día que se eche de menos**,
no antes.

También descartado enganchar el contable a un hook, y esto sí tiene número: inyectar
~300 tokens de resumen en cada prompt de una sesión de 200 turnos se acumula hasta
millones de tokens de relectura, del orden de **3 $ por sesión** — más que el gasto que
pretendería vigilar. El script se ejecuta bajo demanda y su JSON va a fichero, no a la
conversación.

### Lo que hace `scripts/coste-sesiones.py`

Suma las **cuatro clases de token de CADA mensaje** del assistant, atribuidas al modelo
de ese turno y valoradas a las tarifas publicadas de la API (consultadas el 4-sep-2026).
Agrega por sesión, por modelo y por día; tabla legible y `--json`. Es lo que hoy se saca
a mano con el `grep` del `CLAUDE.md`, que solo da **un** número de **una** sesión.

La diferencia con `calibrar-umbral.py` es la que justifica que sean dos scripts y no
uno: aquél mira el `usage` del ÚLTIMO mensaje, o sea **el tamaño del contexto** en ese
instante. Éste suma todos. **Un número es una foto; el otro es la factura.**

Sin dependencias fuera de la librería estándar, no escribe nada, salida 0 siempre. Tarda
**3 segundos** sobre los 286 MB de transcripts de esta máquina.

### Cuatro hallazgos del formato, todos medidos antes de escribir el código

Ninguno estaba documentado en el repo, y tres de los cuatro cambian el resultado:

- **Sumar las líneas del `.jsonl` infla el gasto un 153 %.** Un mismo `message.id`
  aparece varias veces: una por bloque de contenido dentro del fichero, y además 2.016
  ids están repartidos por 55 ficheros distintos, porque al reanudar o bifurcar una
  sesión Claude Code **copia la historia anterior al `.jsonl` nuevo, con su `usage`
  intacto**. Medido sobre todo el disco: **4.570,30 $ sumando líneas contra 1.808,81 $
  reales**. Se deduplica por `message.id` en toda la carpeta y cada mensaje se atribuye
  a su aparición más antigua, que es la sesión que lo pagó.
- **El top-level de `usage` no siempre es el total.** Cuando existe `usage.iterations`,
  manda la suma de las iteraciones. De 11.572 mensajes únicos, 11.515 coinciden con su
  top-level y **dos no**: uno con una iteración `fallback_message` cuyo top-level declara
  129.803 tokens de lectura mientras las iteraciones suman 290.849; y otro **con el
  top-level todo a cero** mientras su única iteración declara 919.625 tokens de lectura,
  casi medio dólar invisible. En agregado son 0,61 $ (0,03 %), pero es la clase de error
  que no avisa: el caso normal sale idéntico y el raro sale mal.
- **El 96,8 % de las escrituras de caché son de TTL de 1 hora**, que cuesta 2x la tarifa
  base, no 1,25x como las de 5 minutos. Valorarlo todo a 1,25x subestimaría esa partida
  en un 60 %. El desglose viene en `usage.cache_creation` y estaba completo en el 100 %
  de las escrituras.
- **Las tarifas de caché se guardan, no se derivan.** La regla general es 1,25x / 2x /
  0,1x sobre la entrada, pero la lectura de caché de Claude Fable 5.1 es **0,025x**.
  Derivar habría multiplicado por cuatro esa fila sin que nada avisara — y Fable 5.1 ya
  aparece en los transcripts de esta máquina.

### El dato que confirma la regla de cortar sesión

`CLAUDE.md` dice que el 58 % del gasto es `cache_read` —reenviar lo ya dicho—, medido en
agosto sobre `lizar-asistente-aula` en la OTRA máquina. Medido ahora aquí, con otro
código, otro periodo y otros repos: **56 % en los últimos 7 días, 62 % sobre todo el
disco**. La regla no se apoyaba en una casualidad de un repo.

De paso, el orden de magnitud del gasto real de esta máquina: **1.807,66 $ en 120
sesiones** entre el 13-ago y el 4-sep; **747,31 $ solo en los últimos 7 días**.

### Verificación

- Cotejado contra un cálculo independiente escrito aparte sobre una sesión aislada
  (`1ab6bf3b`): **151 mensajes, 25.204.953 tokens, 18,99 $** por las dos vías, cifra a
  cifra.
- Transcript sintético con los cinco casos borde: modelo desconocido, id con sufijo de
  fecha (`claude-haiku-4-5-20251001`), modo rápido `/fast`, mensaje `<synthetic>` y
  top-level a cero con iteración real. Los cinco salen como debían.
- Ejecutado desde **PowerShell**, que es donde lo va a correr Oscar, sin problemas de
  acentos en consola.

**Tres estados, nunca colapsados** (misma doctrina que `auditar-sesiones.sh`): un modelo
sin tarifa conocida NO vale 0,00 $ —eso se lee como «gratis»—, sino `s/tarifa`, y la fila
que lo contenga se marca `68.50+?`. En el JSON, `coste_incompleto: true`.

### Queda para después

El **«sueño»**: script hermano de `auditar-sesiones.sh` que revise a diario y proponga
mejoras sin ejecutarlas. Esta entrada es su sitio de partida.


## 2026-09-03 — [PC Nuevo] El discriminador de la rama «no aparece» pasa del `mtime` al recuento de líneas, y el banco de pruebas queda COMMITEADO

Arreglo de lo diagnosticado en la entrada de aquí abajo. Sección `1d` de
`hooks/sessionstart-leer.sh`, dentro del `else` de «difieren», rama en la que el
contenido local **no aparece en ningún commit del canónico**.

### Qué cambió

- **Fuera el `mtime`.** Antes: `TS_HEAD <= M_LOCAL` («¿el canónico se commiteó antes de
  que tú tocaras tu fichero?») separaba «manda el tuyo» de «han cambiado los dos». Ahora
  el discriminador es el `diff`, que ya se calculaba dos líneas más arriba para el texto
  `$TAMANO`:
  - `SOLO_TUYA > 0 && SOLO_CANON == 0` → a tu copia no le falta ni una línea del canónico:
    es un **superconjunto**. «Manda el tuyo, súbelo.» (igual que antes, sin depender de
    fechas).
  - resto → **`=== TU CLAUDE.md Y EL CANÓNICO HAN DIVERGIDO ===`**. Cada lado tiene algo
    que al otro no le ha llegado; ningún `cp` es seguro; `diff` y funde a mano. (El
    titular era «HAN CAMBIADO LOS DOS»; se cambia porque ahora afirma sobre el contenido,
    no sobre el reloj.)
- **`diff --strip-trailing-cr`.** Sin él, un `CLAUDE.md` local en CRLF —lo normal en
  Windows— marca TODAS las líneas como distintas y el veredicto sale siempre «han
  divergido». El hash de la historia ya se comparaba normalizado (`hash-object --path`);
  esto pone el recuento en la misma base.
- **`M_LOCAL` retirada**: solo la usaba el discriminador viejo.

### Por qué el `mtime` fallaba en LAS DOS direcciones

El banco lo enseña al correrlo contra el hook anterior (`bash scripts/probar-1d-deriva.sh
<hook-viejo>` → 6 fallos):

- **Caso de hoy** (local y canónico divergidos, local recién tocado): el viejo decía
  «VA POR DELANTE → `cp` local sobre canónico», que era **la dirección destructiva**
  (habría borrado de la flota la regla de PowerShell). El nuevo: «HAN DIVERGIDO».
- **Superconjunto limpio con el fichero local antiguo** (nadie tocó el `~/.claude/`
  desde hace meses, el canónico acaba de recibir un commit): el viejo daba **falsa
  alarma** de divergencia (`TS_HEAD > M_LOCAL`). El nuevo: «VA POR DELANTE», correcto.
- **Local que borra un bloque que el canónico conserva**: el viejo decía «manda el
  tuyo» y te habría hecho subir ese borrado a la flota. El nuevo: «HAN DIVERGIDO».

### El banco de pruebas, esta vez commiteado

`scripts/probar-1d-deriva.sh` — 15 casos, 23 asserts, cero red. **Extrae en vivo el
bloque de la 1d del hook real** (entre sus marcadores `# ---------- 1d.` y
`# ---------- 2.`) y lo corre con stubs de `hay_tiempo`/`tope`/`saltado` contra un repo
canónico de mentira con historia real. Si alguien edita la 1d, el banco prueba la
versión nueva sin tocar el fichero de test.

El de la entrada del 1-sep («13 casos») **nunca se commiteó** —era un directorio de usar
y tirar y desapareció—, y por eso el fallo de hoy no tenía red de seguridad. Este hook
corre en CADA arranque en las dos máquinas: una regresión aquí rompe el arranque en las
dos, así que el banco vive dentro del repo.

### Lo que NO se tocó, a propósito

- **El canónico avanza SOLO quitando líneas que el local tampoco tiene** →
  `SOLO_CANON == 0` → «VA POR DELANTE». Raro (commit que solo borra + el local ya sin
  esas líneas por su cuenta) y no ejecuta nada solo: el comando sugerido es `git commit`
  interactivo, así que se ve el diff antes. Anotado, no arreglado.
- **Si el canónico estuviera en la RAÍZ de su repo** (no en `config/`), `rev-parse
  --show-prefix` devuelve vacío, `HASHES` se queda vacío y la 1d cae siempre en
  «dirección SIN CONFIRMAR». No pasa en el despliegue real (`bitacora-flota/config/`),
  pero es una trampa latente para quien organice el repo de otra forma.
- El `config/README.md` de `bitacora-flota` **sigue** diciendo «sin construir» y
  mandando el `cp` destructivo. Otro repo, sesión aparte (ya apuntado el 1-sep).



Continúa la entrada del 1-sep de aquí abajo, «El aviso de deriva del `CLAUDE.md`».
**El diseño era correcto y la implementación tiene una rama de menos en la práctica.**
Sección `1d` de `hooks/sessionstart-leer.sh`, lógica entre las líneas ~940 y ~1030.

### Lo que pasó hoy, en vivo

El aviso de arranque del PC Nuevo dijo, literal:

    DIRECCION: manda el TUYO. Su contenido no aparece en NINGÚN commit del canónico
    NO copies el canónico encima del tuyo: borrarías esos cambios. Va al revés.
      cp '/c/Users/Oscar/.claude/CLAUDE.md' '.../bitacora-flota/config/CLAUDE.md'

**Ejecutar ese `cp` habría borrado del canónico la sección entera «Los comandos que se
le dan a Oscar van SIEMPRE en PowerShell»** — 30 líneas, pedidas por Oscar el 30/08 para
las DOS máquinas — y habría empujado esa pérdida a toda la flota. No era una copia
segura: era destructiva en la dirección que el propio aviso recomendaba.

La realidad era divergencia en las DOS direcciones: al local le faltaba la regla de
PowerShell y la comprobación de repos por remoto; al canónico le faltaba el bloque
«INCUMPLIDA EL 02/09/2026» sobre la regla del mensaje de arranque.

### El fallo, exactamente

La entrada del 1-sep ya describe la rama buena:

> **No aparece** → llevas cambios que el repo no ha visto nunca. Solo aquí se mira la
> fecha, y solo para separar dos cosas: «el tuyo es el nuevo, súbelo» de «han cambiado
> los dos, funde a mano».

**Esa segunda rama no se disparó, y el motivo es el discriminador: el `mtime`.** Mi
local se había editado después del último commit del canónico, así que la fecha dijo
«el tuyo es el nuevo» — que es cierto y a la vez irrelevante, porque el canónico TAMBIÉN
había cambiado. La fecha responde «cuál se tocó al final», no «quién tiene contenido que
al otro le falta», que es la pregunta de verdad.

Es la misma lección que esa entrada ya había aprendido para el otro caso —*«el `mtime`
NO vale»*— aplicada a medias: se retiró de la comparación principal y se dejó justo aquí.

### El dato para arreglarlo YA SE CALCULA

Línea ~1027, que cuenta las dos direcciones:

    LINEAS=$(diff "$CLAUDE_LOCAL" "$CLAUDE_CANONICO" | awk '/^</{a++} /^>/{b++} ...')

El aviso incluso lo IMPRIME: *«difieren en 11 líneas que solo están en la tuya y 47 que
solo están en la canónica»*. Tenía `b=47` delante y aun así dijo «manda el TUYO». O sea,
no falta medir nada: falta usar lo medido para elegir la rama.

**Arreglo propuesto** (sustituir el `mtime` por el contenido, en la rama «no aparece»):

- `b == 0` → el local es superconjunto estricto. «El tuyo es el nuevo, súbelo.» Igual
  que ahora.
- `a > 0 && b > 0` → **divergencia en las dos direcciones. Ninguna copia es segura.**
  No dar `cp` en ningún sentido; decir que se funde y ofrecer el `diff` en los dos.

### Cómo se fundió esta vez, por si sirve de patrón

Base el canónico (era superconjunto salvo un bloque), insertado el bloque que solo tenía
el local, resultado idéntico byte a byte en las dos copias (`cmp`), respaldo previo.
Dos trampas que aparecieron y conviene que el arreglo no repita:

- **`diff` a secas da FALSA ALARMA de pérdida** cuando el bloque cambia de posición: hay
  que comprobar con `comm` sobre entradas ordenadas, que es independiente del orden.
- **`sed -n 'X,Yp'` se come los `\r`** de un fichero CRLF, y la fusión sale con finales
  de línea mezclados. Normalizar antes de instalar.

## 2026-09-01 — [PC viejo] El titular del índice afirmaba sobre repos de los que no tenía ni un dato

Sección `0` de `hooks/sessionstart-leer.sh`. La rama de «sin movimiento» no miraba
`SIN_DATOS`: con **27 de los 40 vigilados sin ninguna fila en el servidor**, imprimía
*«Sin movimiento en ninguno de los repos vigilados»* y el aviso de SIN DATOS salía
**después, en párrafo aparte**. El titular tranquilizaba y la letra pequeña lo desmentía.
Coste real esa mañana: 13 repos movidos que no se miraron, uno **21 commits por detrás**.

Un aviso que hay que leer entero para no sacar la conclusión contraria no es medio aviso:
es el fallo silencioso de siempre con mejor presentación.

### Los vigilados son TRES montones, no dos

El arreglo no es redactar mejor, es dejar de mezclar cosas que no se saben igual:

- **`SIN_DATOS`** — el servidor no sabe nada de ellos.
- **`NUEVOS`** — el servidor sí sabe, pero esta máquina no los seguía. No hay contra qué
  comparar, así que tampoco se sabe si se han movido.
- **`COMPARABLES`** — los únicos de los que decir «sin movimiento» es **cierto**.

El titular habla solo de `COMPARABLES` y **dice cuántos son**. Si hay resto, lo nombra y
manda al detalle. Si no hay ni un comparable, el titular es «HOY NO DICE NADA»: eso no es
«sin movimiento», es «no se sabe», y decirlo de otra forma es mentir con buena letra.

### El tercer montón no estaba previsto: lo destapó la siembra

Un repo **sin marca local** se comparaba contra vacío, daba distinto, y salía como
`CAMBIADO`. Con 13 filas nadie lo notó. Al sembrar las 27 que faltaban, el arranque
siguiente habría anunciado **27 movimientos inventados** — en el hook que se acababa de
arreglar por afirmar de más. Y no era un caso raro esperando a la siembra: pasaba igual
cada vez que se ampliaba `repos.txt`, en bloque y sin que nadie lo relacionara.

Ahora salen como `NUEVO`, en su propio párrafo, diciendo lo que son: entran hoy, de estos
no se sabe, desde mañana avisan como los demás. **Con tope de 20 nombres** — el diseño
apunta a 200 repos y una lista de 200 se comería media inyección de las 10.000 que admite
Claude Code. Los `CAMBIADO` no llevan tope a propósito: esos piden actuar y llegan de
pocos en pocos.

### Lo que NO se hizo, y es la mitad del valor

**No se sustituyeron los webhooks por un barrido local.** Ya se probó: `ls-remote` por
repo es lineal (~4 s por repo en Windows) y rompió el arranque el 29-ago; la variante con
subprocesos se midió en **41 s** contra un presupuesto de 45 que ese día ya se había
gastado a los 25. Cambiar la red por subprocesos no arregla nada. Lo añadido a la sección
0 son **dos `grep -c` sobre un fichero temporal local**: el coste sigue siendo constante
en el número de repos, que es la razón entera de que existan los webhooks.

De rebote apareció un accidente: `SIN_DATOS=$(grep -c ... || echo 0)` producía `"0\n0"`
cuando no había coincidencias (grep imprime `0` **y** sale con código 1, así que el
`|| echo 0` también corría). El `[ -gt 0 ]` reventaba y el `2>/dev/null` se comía el
error, o sea que la condición salía falsa por la razón equivocada. Funcionaba por
casualidad; ahora el titular depende de ese número y ya no puede permitírselo.

## 2026-09-01 — [PC viejo] Sembrar el estado sin meter una credencial en el servidor

`scripts/sembrar-estado.sh`, nuevo. Los webhooks solo avisan de pushes **futuros**, así
que `estado.txt` nace vacío y se llena repo a repo. Para un repo que nadie toca eso no se
llena **nunca**: 27 de 40 llevaban semanas en «no se sabe». Ejecutado hoy, quedan **0**.

### El token no se mueve del PC, y ese es el diseño entero

`receptor-webhook.py` explica por qué el servidor no pregunta a GitHub: guardar allí un
token de lectura sobre todos los repos amplía el botín de quien entre, y ese servidor ya
guarda los `.env` de todos los agentes. **Ese razonamiento sigue en pie.** La API se
consulta **desde este PC**, con el `gh` que ya estaba autenticado, y al servidor solo le
llega una lista de nombre+SHA por SSH. No queda ninguna credencial nueva allí, ni de paso.

Una llamada GraphQL paginada para los 42 repos de la cuenta (**8,4 s**), no un GET por
repo. No entra en el presupuesto del hook porque esto se lanza a mano, pero un script que
tarda un minuto se lanza la mitad de veces que uno que tarda ocho segundos.

### Solo añade, y aborta si le pisan

Un repo con fila tiene un dato **mejor** que el nuestro: viene de un push real, con su
hora. El nuestro es una foto de ahora mismo. Así que solo se añaden los que faltan.

El riesgo es que llegue un webhook entre la lectura y la escritura. Viaja el `md5` del
fichero y se **vuelve a comprobar en el servidor, en el mismo comando que renombra**: si
no cuadra, no se escribe nada y se dice que se relance. El renombrado es atómico, igual
que el `os.replace` del receptor.

La 4ª columna `sembrado` marca la procedencia y **desaparece sola** con el primer push de
verdad: el receptor conserva las columnas extra y las sustituye al actualizar. Probado
contra el fichero real antes de darlo por bueno — 29 marcas, un push simulado la baja a 28
y deja la fila con el formato normal.

### Sí se siembran los archivados, y no es incoherencia

`sincronizar-webhooks.sh` los salta porque GitHub no deja ponerles webhook. **Justo por
eso hay que sembrarlos aquí**: nunca recibirán un push, nunca se llenará su fila, y se
quedarían en «no se sabe» de por vida cuando en realidad sabemos que no se pueden mover.
Sembrados, el índice dice de ellos la verdad. Son `clon-avatar` y `agente-reclamaciones`,
que no están en `repos.txt` y que el `CLAUDE.md` manda no clonar; tener su fila no invita
a nada, solo cierra un «no se sabe» permanente.

### Tres cosas medidas que no cuadraban con lo que se traía

- Eran **40 vigilados y 13 con datos**, no 19 y 46. Los 27 sin datos sí eran exactos.
  En el código quedó lo medido, no lo recordado.
- **El índice nunca ha contestado «mi clon local está por detrás».** Contesta «el remoto
  se ha movido desde mi última sesión», que es otra pregunta. El repo con 21 commits de
  retraso no lo cubre este mecanismo ni antes ni después de sembrar. **Sigue sin construir**,
  y conviene no confundirlo con lo que se arregló hoy.
- Al simular el arranque se descubrió que ejecutar el hook de verdad **habría pisado el
  marcador** y tragado los cambios del día en silencio. Todas las pruebas se hicieron
  sobre una copia; el marcador de esta máquina no se tocó.

## 2026-09-01 — [PC Nuevo] El aviso de deriva del `CLAUDE.md`: decir que difieren no sirve si no dices en qué dirección

Sección `1d` de `hooks/sessionstart-leer.sh`. Compara el `~/.claude/CLAUDE.md` de esta
máquina con la copia canónica de `bitacora-flota` y, si se han separado, dice **cuál de
las dos manda**. Local, cero red, **0,28 s** cuando cuadran, dentro del `PRESUPUESTO`.

### Por qué no basta con «avisa si difieren», que es lo que se propuso el 29-ago

Hoy se vio el caso real: la copia canónica llevaba **tres días por detrás** de la de esta
máquina **y su propio README mandaba restaurarla encima** (`cp config/CLAUDE.md
~/.claude/`). Un aviso que dice «difieren» y calla la dirección deja como única guía la
documentación, y ese día la documentación llevaba a machacar el fichero bueno con el
viejo. Callar la dirección no es medio aviso: es el mismo fallo con otra cara.

### Cómo se decide la dirección, y por qué el `mtime` NO vale

Un `cp` o un `git pull` reescriben el fichero y le ponen la hora de HOY sin que su
contenido sea más nuevo. **La fecha miente justo en las dos operaciones que más se usan
aquí.** Lo que no miente es la historia de git: se calcula el blob del fichero local y se
busca entre los commits del canónico.

- **Aparece** → tu copia es una versión ANTERIOR. Vas por detrás, y `cp` canónico → local
  es seguro: lo tuyo está guardado en un commit, no pierdes nada. Se dice de cuál y
  cuántos commits llevas de retraso.
- **No aparece** → llevas cambios que el repo **no ha visto nunca**. Copiar encima los
  destruye. Solo aquí se mira la fecha, y solo para separar dos cosas: «el tuyo es el
  nuevo, súbelo» de «han cambiado los dos, funde a mano».
- **El caso ambiguo se dice como ambiguo.** Inventar una dirección sería peor que callar.

Hay una cuarta rama que **la apareció el banco, no el diseño**: tu fichero es exactamente
el último commit y lo único que difiere son ediciones **sin commitear** del canónico. Caía
en «vas por detrás», que remataba con *«copiarlo encima es SEGURO»* — y no lo es: te
llevarías trabajo a medias que no está en git y que no tiene nadie más. Ahora esa rama no
da dirección: dice que mires el `git diff` antes de tocar nada.

Todo en una sola llamada a `git log --raw --no-abbrev`, que ya trae el blob resultante de
cada commit en la columna 4: la alternativa (`rev-parse` por commit) son N procesos, y en
Git Bash el proceso cuesta más que el trabajo.

### Dos detalles que sin ellos el veredicto sale al revés

- **`hash-object --path`**, no `hash-object` a secas: aplica los atributos de git, o sea
  la normalización de fin de línea de `*.md text`. Con un CRLF en el árbol de trabajo, el
  hash no coincidiría con ninguno de la historia y la máquina con CRLF diría siempre «vas
  por delante». El banco lo prueba de rebote: su repo de pruebas no tiene
  `.gitattributes`, `autocrlf=true` escupe el aviso de LF→CRLF, y los casos aciertan.
- **`rev-parse --show-prefix`**, no `--show-toplevel`: en Git Bash `--show-toplevel`
  devuelve `C:/Users/…` y la ruta configurada es `/c/Users/…`, así que recortar una de la
  otra no recorta nada. Es el mismo peaje de traducción de rutas que mordió al borrador
  esta mañana, en otra esquina.

### Un caso que no se pidió y salía gratis: cuadrar con una copia caducada

Si el clon del repo canónico tiene commits **ya traídos y sin fusionar** que tocan el
fichero, estar «al día» contra lo que hay en disco es falso. Se sabe **sin red**, mirando
la rama de seguimiento que dejó el último `fetch` (`rev-list --count HEAD..@{u}`). Cuadrar
con una copia caducada se lee exactamente igual que estar al día: el mismo fallo, un paso
más atrás.

### DÓNDE VA LA SECCIÓN LO DECIDIÓ UNA PRUEBA, NO EL GUSTO

Primero se puso detrás de la 2c, que es su familia temática. En la primera prueba en vivo
**el aviso salió cortado justo después de su titular**: 10.514 caracteres contra el techo
de 10.000, y el techo global recorta por el final.

O sea: **la pieza que existe para que un aviso no se pierda en silencio, se perdió en
silencio.** Se movió a `1d`, por delante de la bitácora de flota y de la 2c. El criterio,
que vale para lo que venga: **delante va lo que no se puede leer en ningún otro sitio.**
La bitácora de flota, si la recortan, dice dónde leerse entera; esto no.

### Probado

Banco con un repo canónico de mentira e historia real, 13 casos: iguales, local en la
historia, local con cambios propios más nuevo, los dos cambiados, canónico ausente, local
ausente, canónico fuera de git, canónico sucio con el local por detrás de verdad, clon con
commits sin fusionar, canónico sin configurar, sin presupuesto, local igual al último
commit con el canónico a medio editar, y ese mismo caso tras separarlo en rama propia.

Y en vivo contra la historia real de `bitacora-flota`: dándole como «local» la versión de
`6ff85a8` (29-ago 18:13), canta **«vas por detrás, 1 commit, el último del 1-sep 12:29, 12
líneas solo en la tuya y 80 solo en la canónica»**. Con los ficheros de verdad, que hoy
coinciden, **no dice nada** — que es lo que tiene que hacer.

### Lo que NO resuelve, y lo que queda

- **Está apagado por defecto** (`BITACORA_CLAUDE_CANONICO` vacío): la ruta depende de cómo
  se llame el repo que guarde la copia, y el hook no da por hecha ninguna organización.
  Puesto ya en el `bitacora.conf` de ESTA máquina. **El PC viejo tiene que añadir esas dos
  líneas o allí la sección no corre**, y lo único que se lo va a decir es la foto de
  configuración de la 2c.
- **Sin `fetch`, el remoto no existe.** Si nadie ha traído nada al clon, `HEAD..@{u}` no
  sabe de commits nuevos. Es el precio de no tocar la red, y está asumido.
- **Avisa, no obliga.** Sigue habiendo que copiar a mano.
- **El `config/README.md` de `bitacora-flota` sigue diciendo que esto está «sin
  construir», y sigue mandando el `cp` en la dirección que costó el susto de hoy.** Hay
  que corregirlo, y es otro repo: sesión aparte.

## 2026-09-01 — [PC Nuevo] El borrador mecánico existe, vive FUERA del repo, y `SessionStart(compact)` ya lo entrega

La pieza que quedaba del diseño de esta mañana: `scripts/borrador-sesion.sh` +
`scripts/borrador-leer-transcript.js`. Redacta —sin modelo, sin coste, sin red— la
materia prima de una sesión leyendo su transcript y el `git log`. **En ningún
`BITACORA.md` escribe nada, nunca.**

### La decisión que más se pensó: dónde vive

En `$HOME/.claude/bitacora-borradores/`, **fuera de cualquier árbol de trabajo de git**,
y no en el repo detrás de un `.gitignore`. Tres razones, en orden de peso:

1. **«Nunca commiteado» tiene que ser estructural, no una línea.** Una línea de
   `.gitignore` la borra un editor descuidado, la salta un `git add -f`, y no existe en
   una copia recién clonada. Es el criterio del propio `CLAUDE.md`: si cumplir la regla
   exige acordarse, mecanismo. Fuera del árbol no hay nada que fallar.
2. **No añade exposición nueva.** El borrador es una vista derivada del transcript, que
   ya está en `$HOME/.claude/projects/` con el mismo contenido y las mismas
   protecciones. Dejarlo ahí no mueve nada de sitio; **meterlo en el repo sería la
   primera vez que el mapa operativo entra en un árbol de trabajo de git.**
3. Es donde ya vive el resto del estado del sistema (`bitacora-sesiones`,
   `bitacora-visto`, `bitacora-leido`, `bitacora-rutas`).

En el `.gitignore` hay igualmente una línea `bitacora-borradores/`, **etiquetada como
cinturón y no como mecanismo**: solo cubre que alguien apunte `BITACORA_BORRADORES`
dentro de un repo.

### Qué lleva, y el hueco que se deja vacío a propósito

Seis secciones: identidad de la sesión (con **¿anotó? medido contra el artefacto**),
**los prompts del usuario literales**, ficheros escritos, comandos ejecutados, commits
de la ventana y estado del repo. Y la sexta es `descartado`, **vacía y explicando por
qué lo está**: lo que se descartó no deja artefacto —no hay commit de lo que no se
hizo— y rellenarlo con algo verosímil es la forma exacta de los cuatro fallos
silenciosos. El borrador señala el hueco; no lo finge.

**Dos correcciones al diseño de esta mañana, las dos por no poder cumplirlo tal cual:**

- El diseño pedía «lo que queda sucio **al cerrar**». **Eso no se puede tener**: el
  borrador se escribe después, y `git status` solo sabe de ahora. En vez de colar el
  estado de hoy como si fuera el del cierre, la sección lleva la edad de la sesión y
  **avisa en grande cuando pasan de 15 minutos**. Un dato correcto presentado como
  respuesta a otra pregunta es el fallo de siempre.
- El diseño decía «ficheros tocados, de los `Edit`/`Write` del transcript». Contra
  ficheros reales eso **miente por omisión**: la sesión de esta mañana hizo 57 llamadas
  a `Bash` y solo 7 a `Edit`, o sea que casi todo su trabajo era invisible. Se añade la
  lista de comandos (primera línea de cada uno) **y el hueco se dice dentro del propio
  borrador**, junto a la sección que lo tiene.

### Los dos disparos

- **Arranque (sección 1c).** Cuando el auditor canta `SIN-ANOTAR`, se prepara el
  borrador de esa sesión y **se inyecta solo la RUTA, nunca el contenido**: el borrador
  ocupa decenas de KB y pasarse de `MAX_CHARS_TOTAL` descarta el envío ENTERO sin
  avisar. La ruta del transcript se lee del bloque `PENDIENTES` del auditor en vez de
  reconstruirla: dos sitios calculando la misma ruta se separan en cuanto uno cambie, y
  entonces el borrador describiría una sesión distinta de la que el auditor acusa.
- **`SessionStart(compact)`**, que es el punto que quedó marcado con un comentario en el
  hook. Y ahí está su valor de verdad: **la compactación se lleva por delante justo el
  detalle que hace falta para anotar**, mientras que el transcript sigue entero en
  disco. Se escribe el borrador (`--rehacer`: la sesión sigue viva y su transcript
  crece) y se inyectan 1.352 bytes con la ruta. **Sigue sin reinyectarse la bitácora y
  sin tocarse `$VISTO` ni `$LEIDO`** — comprobado por `mtime` antes y después.

### `node`, y no `awk`

No añade dependencia: `node` ya es requisito documentado y `sessionstart-leer.sh` no
puede emitir su JSON sin él. A cambio se gana lo único irreemplazable del fichero: **los
prompts literales**. Desescapar JSON a mano en `awk` (`\"`, `\`, `\n`, `\uXXXX`)
corrompería en silencio justo el campo que no se puede reconstruir de ningún otro sitio.

**Y dos procesos, no ocho.** La primera versión pedía a `node` cada campo y cada sección
por separado: **3,5 s**. Uno extrae y otro compone: **1,1 s**, y **0,44 s** si el
borrador ya existe (atajo por glob del id corto, antes de arrancar nada). Es la lección
del auditor otra vez —lo caro no es el trabajo, son los procesos— y aquí no es
cosmética: el hook de arranque ya se pasó de presupuesto dos veces esta mañana.

### El bug que solo aparece en Windows

`MSYS2_ENV_CONV_EXCL='*'` en la llamada a `node`. Git Bash **traduce las variables de
entorno que parecen rutas POSIX** antes de dárselas a un binario de Windows, y
`node.exe` lo es: `B_RAIZ=/c/Users/…` le llegaba como `C:/Users/…`, y el borrador salía
con una ruta que el script nunca había escrito. Trivial en consecuencia, **idéntico en
mecanismo** a lo que este proyecto persigue: un dato transformado en silencio.

### Probado

Contra transcripts reales: las **dos deudas conocidas** (`AlcoholTax-IA` 25-ago, 335
turnos, 2,1 MB → borrador de 22 KB; `lizar-informes` 27-ago) y la sesión de esta mañana.
Degenerados: fichero vacío, basura sin JSON, sin marcas de tiempo, fuera de git, sin
argumentos, transcript inexistente — **todos salen con código 0, sin escribir y
diciendo por qué**. Y los casos que importan de verdad, con fixtures a medida:
`tool_result` NO se cuela como prompt, `Read` NO cuenta como fichero escrito, las
vallas ` ``` ` dentro de un prompt no rompen el bloque, los `\n` de un comando
multilínea no arrastran la segunda línea, y las líneas ilegibles **se cuentan y se
dicen** en vez de saltarse.

Las dos ramas de fallo del hook, provocadas a mano: sin `borrador-sesion.sh` dice que no
lo encuentra; con él pero sin borrador, dice que se intentó y no salió. **Ninguna de las
dos calla** — la diferencia entre «no hay nada» y «no lo sé» es medio proyecto.

Coste del arranque en el repo con deuda: **19 s / 25 s de presupuesto, `ok`**, con el
borrador nuevo incluido. Y el aviso de drift de la sección 2c volvió a hacer su trabajo:
cantó las 5 variables nuevas sin documentar en el mismo momento de estrenarlas.

### Se adelanta al plazo del propio diseño, y conviene decirlo

El diseño de esta mañana ponía el borrador **detrás de dos semanas midiendo**. Se
construye antes porque el auditor ya trajo el dato que faltaba —**dos deudas reales, de
hace días, que nadie sabía**— y porque esta pieza no puede causar el quinto fallo: no
escribe en ningún repo, no manda nada por red, y lo peor que hace es dejar un fichero de
20 KB en `$HOME` que nadie lee.

### Siguiente

Medir. Ahora hay las dos mitades —quién no anotó y con qué reconstruirlo— y **ninguna se
ha usado todavía en caliente**. Lo que falta saber es si el agente, al ver la ruta,
abre el borrador y escribe la entrada; y si el hueco de `descartado` se rellena o se
ignora. La pasada con modelo sigue fuera, y ahora sí se podrá decidir con números.

## 2026-09-01 — [PC Nuevo] El auditor ya está cableado al arranque, y `sessionstart-leer.sh` por fin distingue `source`

Los dos puntos de "Siguiente" de la entrada de abajo, hechos en el mismo cambio a
`hooks/sessionstart-leer.sh`.

### 1. `source=compact` ya no reinyecta nada

El hook no leía stdin: corría idéntico en `startup`, `clear`, `resume`, `compact` y
`fork`. En `compact` eso hacía daño y estaba diagnosticado — el evento salta JUSTO
DESPUÉS de compactar (contexto recién reducido a propósito por caro) y el hook le volvía
a meter encima hasta 10.000 caracteres de bitácora. Y peor: la sección 0 pisaba el
marcador del índice (`$VISTO`) y la sección 1 avanzaba el de lectura (`$LEIDO`), así que
**el siguiente arranque de verdad ya no veía lo que se había movido**.

Ahora se lee stdin con dos `sed` (sin `jq`, no se da por instalado) y **en `compact` el
hook sale antes de tocar nada** — deja una línea `SALTADO` en el log (un salto en
silencio es justo el fallo que este proyecto persigue) y nada más. `clear` NO entra en
el filtro a propósito: ahí el contexto se vació y reinyectar SÍ es lo correcto. `resume`
y `fork` se dejan como estaban — no eran el bug de hoy. Comprobado: `compact` sale con
código 0, stdout vacío, línea en el log; `startup`/`resume`/`clear` corren enteros.

Cuando exista la pieza de escritura automática, **este es el punto donde `compact` tiene
que enganchar** (ver la entrada de abajo). Hay un comentario en el hook que lo dice.

### 2. El auditor corre al arrancar (sección 1c), dentro del presupuesto

`scripts/auditar-sesiones.sh` se invoca desde la sección nueva 1c, con `$RAIZ` y
`$SESION_ID` (la sesión actual se excluye: sigue viva y puede anotar). **v1 SOLO
INFORMA**: si hay líneas `SIN-ANOTAR`, se inyecta un bloque con ellas; si no, silencio.
No escribe borradores, no toca ningún repo.

Respeta el presupuesto de la cabecera como pedía la entrada de abajo: `hay_tiempo 6`
antes de arrancarlo, `timeout "$(tope 8)"` al lanzarlo, y `saltado()` si no cabe — con
lo que la degradación aparece en el "ESTA LECTURA VA INCOMPLETA" del final. El auditor
es LOCAL (cero red) pero cuesta ~3,8 s medidos, y meterlos a ciegas en un hook con plazo
duro de 45 s es literalmente cómo murió el hook el 28-ago.

Probado de punta a punta: desde `bitacora-project` (sin deuda → silencio, 2,7 s el
auditor solo, 12 s el hook entero) y desde `AlcoholTax-IA` (deuda conocida del 25-ago,
335 turnos → el bloque `AUDITORÍA:` aparece con esa línea, hook a 16 s/25 s, `ok`).

### 3. De paso: el `.example` ya documenta las 7 variables del auditor

`bitacora-project@c6dad2a` añadió el auditor pero no documentó sus variables, así que la
sección 2c del propio hook cantaba "el CÓDIGO las lee pero el .example no las documenta"
**en cada arranque**. Añadidas a `bitacora.conf.example` con los defaults del 1-sep y su
porqué: `BITACORA_AUDITORIA_{UMBRAL_TURNOS,DIAS,RECIENTE_MIN,VENTANA_HORAS,GRACIA_MIN}`,
`BITACORA_PROYECTOS`, `BITACORA_REGISTRO_SESIONES`. El aviso de drift ya no sale.

### Siguiente

La escritura automática de verdad (el borrador local, nunca commiteado, que describe la
entrada de abajo). Los dos canales al agente —`SessionStart` y `UserPromptSubmit`— ya
están cableados; falta la pieza que redacta el borrador mecánico y el `SessionStart(compact)`
que lo entregue como deuda.

## 2026-09-01 — [PC Nuevo] El auditor ya corre y encuentra dos deudas reales — y de paso: el transcript NO está ordenado por fecha

Construido el paso 1 del diseño de la entrada anterior: **`scripts/auditar-sesiones.sh`**
(solo lee, no escribe nada en ningún repo) y **`hooks/sessionend-anotar.sh`** (una línea
por cierre). El registrador ya está cableado en `settings.json` como **entrada propia**
bajo `SessionEnd`, junto a la de la foto, no dentro de ella.

### Dos deudas reales, comprobadas contra el log de commits

- **`AlcoholTax-IA`, 25-ago, sesión de 335 turnos** cerrada a las 20:07. El último commit
  de bitácora de ese día fue a las 09:52. Nada entre medias.
- **`lizar-informes`, 27-ago, sesión de 43 turnos** cerrada a las 16:25. Último commit de
  bitácora, 10:07.

Las dos existían desde hace días y **nadie lo sabía**. Es exactamente el hueco que el
auditor viene a tapar: no que el agente se olvide mucho, sino que cuando se olvida no
queda rastro de que se olvidó.

### El bug que solo aparece contra ficheros reales

**El `.jsonl` de una sesión NO está en orden cronológico.** Una sesión REANUDADA escribe
arriba la marca de reanudación y copia debajo la historia previa. Medido en
`427e04d6`: **línea 1 = 14:04:21, línea 3 = 13:32:17.**

La primera versión sacaba inicio y fin con `head -1` / `tail -1`. Con eso, esa sesión
salía con **inicio == fin** y se declaraba `SIN-ANOTAR` siendo falso. Se arregla
recorriendo el fichero y quedándose con el mínimo y el máximo (ISO 8601 se ordena como
texto, así que comparar cadenas basta).

Es la lección de siempre, cobrada otra vez: **probar contra el caso feliz inventado no
sirve.** Contra los 64 transcripts del disco salió a la primera.

### Sesiones ≠ conversaciones, y esto corrige un número que di esta misma mañana

Al reanudar, Claude Code crea un fichero NUEVO con la conversación entera duplicada. En
`lizar-asistente-aula` había **8 ficheros pero solo 4 conversaciones**:

```
08-26 11:17 -> 08-26 12:50   2128db5b  ┐ misma conversación
08-26 11:17 -> 08-31 15:26   afec2dc1  ┘
08-31 15:32 -> 08-31 16:03   ef7ca647  ┐
08-31 15:32 -> 08-31 16:04   427e04d6  ├ misma conversación
08-31 15:32 -> 08-31 17:48   c48e0681  ┘
```

Así que el «39 sesiones» y el «15 de 16» de la entrada anterior **cuentan ficheros, no
conversaciones: el denominador está inflado.** La conclusión de fondo no cambia
(compactaciones = 0, y anotar funciona hoy por prosa), pero el dato hay que leerlo así.

### Cuatro estados, no tres

El diseño decía tres. Contra datos reales hizo falta un cuarto: **`CONTINUADA`**. Sin él
el auditor cantaba deuda **por cada corte de sesión** — o sea, castigaba justo la
disciplina que queremos. De las 3 deudas que dio la primera versión, **2 eran conducta
correcta**: un corte limpio (12:50 → 12:51) y una reanudación.

Se distinguen dos causas a propósito, porque meterlas en una sola condición («alguien
seguía trabajando cuando acabé») era tan ancha que una sesión larga y **concurrente**
absorbía a todas las que solapaba y **habría tapado deuda real** — la dirección
silenciosa. Ahora: `CADENA` = la siguiente arranca donde ésta acaba (±5 min);
`REANUDADA` = otro fichero con el mismo arranque (±2 min) que termina más tarde.

Y `CONTINUADA` se cuenta y se dice, no se esconde: colapsarla con `ANOTADA` sería el
fallo de siempre.

### El coste, que casi reconstruye la avería del 28-ago

Primera versión: **9,7 s** en el repo más cargado (grep+sed+sort+grep -c = tres procesos
por fichero). El hook de arranque tiene 25 s de presupuesto, la red ya se come 10-20 y el
plazo duro son 45. **Meter ahí 9,7 s habría recreado literalmente el cuarto fallo
silencioso desde la pieza que viene a impedirlo.**

Bajado a **3,8 s** pasando a **un proceso por CARPETA** (un `find` + un `awk` sobre la
lista entera) en vez de tres por fichero. Lo caro no era el trabajo, eran los procesos:
en Git Bash cuestan más que lo que hacen, cosa que ya estaba escrita en la cabecera de
`sessionstart-leer.sh` y que hubo que volver a aprender. **Los veredictos son idénticos
antes y después**, comprobado.

`sessionend-anotar.sh` va sin **un solo subproceso** en el camino normal (ni `cat`, ni
`sed`, ni `date`: `read`, expansión de parámetros, `$EPOCHSECONDS` y `printf %()T`).
Medido: **164 ms**, contra un presupuesto de `SessionEnd` que es de **1,5 s COMPARTIDOS**
entre todos sus hooks — dato nuevo, y es el argumento de por qué no se cuelga de la foto:
su `ssh` puede llevarse el presupuesto por delante.

### Probado

Auditor contra los 64 transcripts y las 13 bitácoras del disco; las dos deudas cotejadas
a mano contra `git log`. Registrador con `HOME` de mentira y cuatro entradas: normal,
sin campos, vacía y basura — las dos últimas salen con código 0 y **sin escribir**.
`settings.json` validado con `node` tras el cambio.

### Limitación conocida, y sale a la cara

`kangurea-web` responde **`NO-SE-PUDO-COMPROBAR`**: sus sesiones se abrieron desde `~`,
no desde el repo, así que no hay carpeta de transcripts que mirar. Es correcto y es el
tercer estado haciendo su trabajo — dice «no sé mirarlo», no «no hay nada». Y es la cara
visible de que **19 de 39 ficheros de sesión corren fuera de cualquier repo**: para ésos
el auditor por repo es ciego, y el arreglo no es código, es «un chat por repo».

### Siguiente

1. Cablear el auditor en `sessionstart-leer.sh`, **respetando su presupuesto** (`tope()`,
   `hay_tiempo()`, `saltado()` si no cabe) — 3,8 s no son gratis ahí.
2. Que ese hook distinga `source`: hoy no lo mira, y en `compact` reinyecta 10.000
   caracteres a un contexto recién compactado y consume el marcador del índice.

## 2026-09-01 — [PC Nuevo] La escritura automática NO se cuelga de `PreCompact`: ese evento lleva una semana muerto, y lo mató nuestra propia disciplina de corte

Diseño decidido, sin código todavía. **Contradice a NOTAS-DE-CAMPO.md**, que desde el
principio ordena los disparos poniendo `PreCompact` el primero. Esa nota se escribió
antes de que existiera la disciplina de cortar a 200.000 tokens; la disciplina funcionó,
y al funcionar dejó sin disparos al mecanismo que se iba a construir encima.

### Lo medido, que es lo que cambia el diseño

- **`PreCompact` dispararía ~nunca.** 27 compactaciones históricas en esta máquina, la
  última el **25-ago**. **Cero en las 39 sesiones desde el 26-ago.** Cortar antes de
  200k evita la compactación por construcción.
- **Anotar no está fallando hoy: 15 de 16.** Sesiones desde el 26-ago en repos con
  bitácora, cruzadas con las entradas del mismo día. La única sin entrada tiene **0
  turnos** (sesión abierta y cerrada). El agente se acuerda.
- **Pero se acuerda por PROSA, no por mecanismo** (CLAUDE.md + el empujón del hook de
  contexto). Por el criterio del propio CLAUDE.md —*si cumplir una regla exige detectar
  un momento → mecanismo*— esa es la configuración frágil. Y lo decisivo: **hoy no
  existe nada capaz de decir que una sesión terminó sin anotar.** Ese 15/16 lo he
  contado yo con un bucle a mano; el sistema no lo sabe.
- **19 de 39 sesiones corren fuera de cualquier repo** (`~`, `~/repos`, `C:\`). Ahí no
  falta memoria: falta destino.

### El error que cometí midiendo, que vale más que la medición

Primero crucé las sesiones con el **`mtime` del `.jsonl`** en vez de con los timestamps
de dentro. Salieron «4 sesiones sin entrada», entre ellas la de **4.112 turnos** de
`agentes-lizar` — y lo dije en voz alta antes de comprobarlo. Es falso: esa sesión anotó
(entrada del 25-ago y `docs(bitacora): cierre corto...` en el log). Su «todo guardado y
subido» era cierto.

**Estuve a punto de acusar de fallo silencioso a la única sesión que hizo las cosas
bien, en la sesión en que venía a diseñar el mecanismo que lo impide.** El fallo es el
de siempre —dar por bueno un indicador en vez de mirar el artefacto— y de ahí sale la
regla nº2 de abajo, que ya no es teórica.

### Restricciones comprobadas contra la documentación, no supuestas

- **`PreCompact` y `SessionEnd` son side-effect only**: no admiten `additionalContext`,
  no honran el código de salida 2, su stderr no llega al modelo. **No pueden hacer que
  el agente escriba.** Esto tumba el diseño obvio de raíz.
- Los únicos canales al agente son `SessionStart` y `UserPromptSubmit`, los dos ya
  cableados y funcionando.
- **`SessionStart` tiene matcher `compact`**: dispara justo DESPUÉS de compactar. Es el
  canal que `PreCompact` no tiene. **`sessionstart-leer.sh` no lee `source` hoy**: corre
  igual en `startup`, `resume`, `clear`, `compact` y `fork`.
- **Los hooks de `SessionEnd` comparten un presupuesto colectivo de 1,5 s**, elevable
  con `timeout` propio. El `ssh` de la foto puede dejar sin aire a cualquier otro hook
  de cierre.

De ahí la frase que ordena el diseño entero:

> **La escritura nunca puede dispararse en el momento en que hace falta. Solo un momento
> ANTES (`UserPromptSubmit`, con la sesión viva) o un momento DESPUÉS (`SessionStart`
> siguiente, como deuda).**

### El diseño

**Qué dispara — tres piezas, cada una haciendo solo lo que puede.**

1. **`SessionEnd` registra, no juzga.** Una línea en un registro local: sesión, cwd,
   repo, timestamps, turnos, tokens, si compactó. **Sin una sola llamada a `git`**: con
   1,5 s compartidos y un `ssh` al lado, cualquier subproceso es el quinto fallo
   silencioso — y en Git Bash lanzar un proceso ya cuesta más que el trabajo que hace.
2. **`SessionStart` audita y habla.** Decide si la sesión contó, comprobando el
   **artefacto**: ¿hay commit que toque ese `BITACORA.md` dentro de la ventana? Si no,
   inyecta la deuda. Local, sin red, dentro del `PRESUPUESTO` de 25 s ya existente.
3. **`UserPromptSubmit` avisa a tiempo.** El aviso de 200k ya dice «anota antes de
   cortar»; le falta el dato de si esta sesión **ya ha anotado o no**.

**`PreCompact` se cablea igual, pero como red de seguridad barata**, no como pieza
principal: cuatro líneas que marcan el registro, emparejadas con `SessionStart(compact)`
que sí puede hablar. Degrada a nada mientras no haya compactaciones, que es el caso.

**Qué escribe si el agente no ha dicho nada: en `BITACORA.md`, NADA. Nunca.** Los hooks
no redactan, y **este repo es PÚBLICO**: un borrador hecho del transcript lleva prompts
literales, rutas e infraestructura — el «mapa operativo» que NOTAS-DE-CAMPO ya avisa que
**no es una credencial y por eso se cuela por el filtro de secretos**. Auto-commitear eso
a un repo público sería el peor fallo disponible aquí, y automático.

Lo que sí: un **borrador local, nunca commiteado**, mecánico y sin coste de modelo —
commits de la ventana, ficheros tocados (de los `Edit`/`Write` del transcript), **los
prompts del usuario literales** (son la intención y las correcciones, y no se derivan de
ningún otro sitio) y lo que queda sucio al cerrar. Materia prima etiquetada como tal, no
una entrada. **`descartado` no se puede generar mecánicamente y no se va a fingir que
sí**: el borrador solo señala dónde estaría.

**La pasada con modelo queda fuera de la v1 a propósito**: cuesta ~0,3-0,6 $ por sesión,
exige guardia contra recursión (la subsesión dispara estos mismos hooks) y sobre todo
**no se puede evaluar sin el auditor que diga cuántas veces hace falta**. La semana
pasada: 1 vez de 16, y esa tenía 0 turnos.

### Cómo se evita el quinto fallo silencioso

Los cuatro anteriores comparten forma: **quien reporta el éxito es quien hizo el
trabajo, y reporta el intento en vez del artefacto.**

1. **Quien audita no es quien escribe.** La auditoría lee `git log` y el transcript del
   disco; **nunca una marca de «hecho» dejada por `SessionEnd`**. Si el cierre no llegó
   a correr —la X, un `kill`, la luz— reconstruye la deuda igual. Es la lección nº4
   literal: el log que medía el éxito lo escribió un proceso que ya estaba muerto.
2. **La evidencia es el artefacto**: «anotada» = existe commit que toca ese
   `BITACORA.md` en la ventana. Ni «el hook corrió» ni «el agente dijo que anotó».
3. **El plazo forma parte de la evidencia**: segundos contra presupuesto en cada línea.
4. **Tres estados, nunca colapsados**: `ANOTADA` / `SIN-ANOTAR` /
   `NO-SE-PUDO-COMPROBAR`. El tercero grita más que el segundo; hoy los tres se ven
   igual, que es por lo que nadie sabe si esto funciona.
5. **La deuda no se consume al leerla**: vive hasta que la resuelve un artefacto.
   Cierra por fin el pendiente de *«un aviso que se consume al leerlo no es un aviso»*.
6. **Se prueba contra los 64 transcripts y las 13 bitácoras reales del disco**, no
   contra el caso feliz. Es la prueba que habría cazado el `awk` y el `printf`/`%`.
7. **La v1 solo informa**: no escribe borradores ni toca ningún repo. Un auditor de solo
   lectura no puede causar un quinto fallo — lo peor que hace es equivocarse en voz alta.

### Va APARTE de `sessionend-foto.sh`, y el motivo es el presupuesto

No se cuelga de la foto. La foto es **idempotente y auto-reparable** (si se pierde el
disparo, el arranque siguiente la rehace); el registro es lo contrario, **su momento es
irrepetible**. Meter lo que no se puede perder detrás de un `timeout 8 ... || true`
pensado para lo que sí, es heredarle el manejo de errores flojo — y con 1,5 s
compartidos, el `ssh` de la foto puede matarlo. Hook propio, `timeout` propio; corren en
paralelo.

### Bug latente que este diseño destapa, aún sin arreglar

**`sessionstart-leer.sh` no mira `source`.** En cada compactación reinyecta hasta 10.000
caracteres de bitácora a un contexto **recién compactado por grande**, y consume el
marcador del índice — la avería de *«un aviso que se consume al leerlo»*, disparada por
un evento que el usuario no ha pedido. Hoy no hace daño porque no hay compactaciones;
en cuanto una sesión se escape del corte, sí.

### Orden de construcción

1. El auditor de solo lectura (`SessionEnd` registra + `SessionStart` audita e informa).
2. Que `sessionstart-leer.sh` distinga `source`.
3. Dos semanas midiendo. **Entonces** se decide si hace falta el borrador mecánico, con
   el número de fallos reales delante — no antes.

## 2026-09-01 — [PC Nuevo] El umbral de AVISO baja de 250.000 a 200.000 tokens: el hook se pone al día con CLAUDE.md

Quedaba **pendiente y anotado como tal** en la BITACORA.md de `lizar-asistente-aula`
(entrada del 1-sep): `CLAUDE.md` ya decía 200.000 desde el 31-ago, pero el hook seguía
avisando a 250.000. Un umbral en la prosa y otro en el mecanismo — la prosa manda, pero
el aviso automático llegaba tarde, que es justo para lo que existe el hook.

`hooks/userpromptsubmit-contexto.sh` línea 63: `BITACORA_CONTEXTO_AVISO_TOKENS` pasa de
`250000` a `200000`. **URGENTE se queda en 400.000**, que sigue viniendo de la
calibración del 29-ago sobre 56 sesiones; lo que se recalibró fue solo el primer escalón.

### Por qué 200.000, medido y no estimado

Los números salen de las 6 sesiones reales de `lizar-asistente-aula` (1.154 turnos,
26-31 ago), no de una intuición:

- **El 58 % del gasto de aquel repo era `cache_read`** — o sea, releerse a sí mismo:
  267 M tokens, 53,49 $ de los 92,35 $ del repo.
- **Cortar ahorra el 77 %.** Los mismos 1.154 turnos: **142,04 $** en una sola sesión
  frente a **36,70 $** cortando cada ~100 turnos.
- **Dónde cae cada umbral.** Al ritmo medido (~900 tokens de contexto nuevos por turno),
  250.000 equivalía al turno ~172 y 200.000 cae en el ~137.
- **Por qué no se baja más.** El óptimo económico está en ~150.000, pero la curva es
  plana entre 60 y 160 turnos, y por debajo de ~40 el **suelo de arranque** (~95.000
  tokens que se recachean, 0,159 $ por corte) se repaga tantas veces que vuelve a
  encarecer. 200.000 captura casi todo el ahorro sin entrar en ese tramo.

### Se cambia en el repo, no en `bitacora.conf`, y esto es lo importante

Tentación evidente: poner la variable en `~/.claude/bitacora.conf` y listo. **Sería
peor.** Arreglaría esta máquina y dejaría al PC viejo avisando a 250.000, y **dos
máquinas con umbrales distintos es peor que las dos con el umbral viejo** — el aviso
dejaría de significar lo mismo según dónde estés sentado. El valor por defecto del
script es lo único que viaja por git a las dos.

Consecuencia práctica: **el otro PC no tiene que hacer nada manual.** Con `git pull` el
umbral nuevo ya está activo. Solo hay que tocar `bitacora.conf` para querer un umbral
distinto del de serie.

### Cambios que acompañan

- **El comentario de la línea cuenta ahora el porqué nuevo**, con los números de arriba
  y de dónde salen. El de antes decía «calibrados el 29-ago sobre 56 sesiones» para los
  dos umbrales, y eso ya solo vale para URGENTE: dejarlo habría hecho que el siguiente
  que lo leyera atribuyera el 200.000 a una calibración que no lo produjo.
- **`bitacora.conf.example` pasa también a 200000.** Documenta el valor por defecto, y
  el `.example` es contra lo que la sección 2c de `sessionstart-leer.sh` compara la
  configuración de cada máquina: dejarlo en 250000 habría convertido el fichero de
  referencia en la fuente de una descuadre que el propio repo se dedica a detectar.
- **Y de paso, un desfase ajeno a este cambio, visto al pasar por el mismo fichero:**
  el `.example` seguía diciendo que el aviso de variables retiradas sale **por stderr**.
  Dejó de ser cierto el 30-ago (commit `b366d34`), que es justo cuando se descubrió que
  el `2>/dev/null` de `settings.json` se lo tragaba; la línea del `.example` se quedó
  sin actualizar. Corregida: ahora dice additionalContext y explica por qué no puede ser
  stderr. Es documentación de una trampa ya pisada una vez, así que costaba más dejarla.

### Comprobado, no supuesto

El hook se ejecutó con un `HOME` de mentira y transcripts sintéticos en cuatro escalones:
**190k calla, 200k avisa, 210k avisa, 410k da el aviso urgente.** El escalón de AVISO
dispara donde debe y URGENTE sigue intacto.

## 2026-08-30 — [PC viejo] La comprobación de configuración era ciega en una dirección

Diagnóstico hecho desde otra sesión (`LIZAR-AIA-WEB`) al ver que el hook avisaba de
**11 claves que faltan** en `~/.claude/bitacora.conf`. Comprobado una a una contra el
default del código: **10 de las 11 no cambiaban nada** (mismo valor que trae el
código por defecto). Solo `BITACORA_IGNORAR` era una diferencia real. Un aviso que
lista once cuando importa una entrena a ignorarlo — justo lo que este proyecto
existe para evitar.

**La causa de fondo**: la sección 2c (añadida el 29-ago) solo comparaba
`bitacora.conf` contra `bitacora.conf.example` en una dirección — qué le falta al
conf. Nunca miraba la contraria: qué lee el CÓDIGO que el `.example` no documenta.
Por ahí se coló `BITACORA_MAX_CHARS_TOTAL`, la palanca que de verdad acota el
tamaño total inyectado (comentario del PC viejo, `~/.claude/bitacora.conf`, ya
avisaba de haberse equivocado una vez confundiéndola con `MAX_ENTRADAS`) — sin
documentar desde que existe. Junto a ella: `BITACORA_REPO_MAX_CHARS`,
`BITACORA_SIN_GIT`, `BITACORA_CUENTA_GITHUB`, `BITACORA_WEBHOOK_URL` y
`BITACORA_WEBHOOK_SECRETO`.

**Arreglado en dos sitios:**

1. `bitacora.conf.example` documenta ahora esas seis claves.
2. `hooks/sessionstart-leer.sh`, sección 2c: la comparación de FALTAN ahora compara
   el default embebido en el código con el valor del `.example`, y solo avisa si
   DIFIEREN de verdad (antes avisaba de cualquier ausencia, sin mirar si cambiaba
   algo). Se añadió una comprobación nueva, código-vs-`.example`, que avisa cuando
   el código lee una clave que el `.example` no documenta — el hueco que dejó pasar
   `MAX_CHARS_TOTAL`. Verificado con una ejecución real del hook: antes de este
   cambio habría señalado 6 claves sin documentar; después, cero.

**Se excluyó a propósito de la comprobación nueva**: `BITACORA_FOTO_MOMENTO`.
Estaba en la lista de "importa documentar" del diagnóstico inicial, pero al mirar
el código sus dos únicos callers (`sessionstart-leer.sh` y `sessionend-foto.sh`)
SIEMPRE lo fijan por código (`arranque`/`cierre`) antes de invocar
`foto-config.sh` — ponerlo en `bitacora.conf` no tendría ningún efecto. Es plomería
interna, como `BITACORA_CONF`, `_LOG`, `_LEIDO`, `_CONTEXTO_MARCAS` y
`_FLOTA_REPO`, que por el mismo motivo tampoco se documentan.

**En la máquina (fuera del repo, no viaja por git):** `~/.claude/bitacora.conf`
(PC viejo) ya tenía el comentario de `BITACORA_INDICE_REPOS` podrido — decía
"DESACTIVADO DE URGENCIA" mientras el valor de la línea de abajo ya estaba activo
desde que la sección 0 pasó a leer `estado.txt` en una sola llamada SSH. Corregido
el comentario, y añadida `BITACORA_IGNORAR` con el valor completo del `.example`
(sin ella, abrir sesión en `repos/referencia/`, `repos/archivo/` o `tools/` habría
creado un `BITACORA.md` ahí — hoy sin daño porque esas carpetas no existían en esta
máquina, pero la trampa estaba armada). **Pendiente: repetir estos dos cambios de
conf en el PC Nuevo**, que tiene su propio fichero y no se ve desde aquí.

## 2026-08-30 — [PC viejo] El aviso de corte de sesión pasa de MB a tokens de contexto

`hooks/userpromptsubmit-contexto.sh` avisaba mirando el peso en bytes del `.jsonl`
(2 MB / 3,5 MB). Medido el 29-ago sobre 56 sesiones de la flota: ese umbral de 2 MB
correspondía a sesiones de entre 58k y 394k tokens de contexto según el caso — un
factor 6,8x de un lado a otro del mismo umbral (rho(MB, tokens) = 0,927: hay
correlación, pero no la precisión que hace falta para cortar en el momento justo).
La causa es que el peso en bytes mezcla bloques de pensamiento y salidas de
herramientas — que engordan el fichero pero no todos entran en el contexto que se
reenvía — con los tokens que sí se facturan cada turno.

**Ahora mide tokens de verdad**: suma `cache_read_input_tokens +
cache_creation_input_tokens + input_tokens` del último turno con `usage` en el
transcript (`output_tokens` no cuenta, no se reenvía). Umbrales nuevos, en
`BITACORA_CONTEXTO_AVISO_TOKENS` (250k) y `BITACORA_CONTEXTO_URGENTE_TOKENS`
(400k) — las viejas `BITACORA_CONTEXTO_AVISO`/`URGENTE` (bytes) quedan retiradas.
Documentado en `bitacora.conf.example`.

Nuevo `scripts/calibrar-umbral.py`: recorre `~/.claude/projects/*/*.jsonl` y
regenera esta distribución (Spearman a mano, sin numpy) para poder recalibrar sin
fiarse de un número escrito una vez en un comentario.

### Un fallo propio, cazado antes de que llegara a la otra máquina

La primera versión mandaba el aviso de "variable retirada" por `stderr`. **No lo
habría visto nadie nunca**: el wrapper de este hook en `settings.json` es
`... 2>/dev/null || true` — descarta stderr siempre, en las dos máquinas. Cualquier
aviso de un hook tiene que ir por `stdout` (el JSON de `additionalContext`), igual
que ya hace la sección 2c de `sessionstart-leer.sh` con sus avisos de configuración
descuadrada. Corregido: ahora usa el mismo canal, con su propio deduplicado por
sesión (una vez y calla, no en cada turno).

**Vale para cualquier hook nuevo de este repo**: si vas a avisar de algo, que sea
por el JSON de salida, nunca por stderr — se pierde en silencio y parece que
funciona porque el hook no falla, exit 0 y todo.

### Qué necesita el otro PC

**Nada manual.** Los umbrales nuevos son el valor por defecto del script; con
`git pull` ya están activos, sin tocar `bitacora.conf`. Solo hace falta editarlo si
se quiere un umbral distinto de 250k/400k (ver `bitacora.conf.example`), o si
`BITACORA_CONTEXTO_AVISO`/`URGENTE` (bytes) estuvieran puestas ahí — no era el
caso en ninguna de las dos máquinas al hacer este cambio, pero si aparecen, el
hook avisa una vez por sesión y toca borrarlas.

## 2026-08-29 — [PC Nuevo] Giro de posicionamiento: el producto es UNA máquina con VARIAS cuentas, no equipos. Y el INSTALAR.md describe un sistema que ya no existe

Conversación con Óscar al cerrar el día. Tres cosas, y la tercera cambia a quién se le
ofrece esto.

### 1. `INSTALAR.md` está desfasado, y es medible

Contado hoy sobre el fichero, no a ojo. Veces que aparece cada pieza construida en los
últimos dos días:

```
webhooks 0 · receptor 0 · foto-config 0 · UserPromptSubmit 0
ESTADO_REMOTO 0 · FLOTA_ENTRADAS 0 · PRESUPUESTO 0
```

**Las instrucciones describen un sistema que ya no existe.** Quien clone el repo hoy
instala la versión de hace dos semanas. Y aun estando al día harían falta SIETE pasos
manuales (clonar, crear la conf y editar la etiqueta, cablear tres hooks a mano en un
JSON, dar acceso SSH, copiar el `CLAUDE.md` canónico, darse de alta en el índice). **No
hay instalador.** Es el mismo modo de fallo de siempre —documentación que afirma algo que
ya no sostiene el código— y hoy se ha dado ya dos veces más: el comentario de
`MAX_LINEAS` en el `.example` y la contradicción del `CLAUDE.md` sobre el hook de
contexto. Van tres en un día.

### 2. Hipótesis sobre equipos: funciona a 5 personas, pero hoy se rompe justo ahí

Óscar pidió hipótesis, no «hasta que no se pruebe no se sabe». Va con su porqué.

**Lo que escala tal cual:** git ya resuelve N escritores; el índice por webhooks es O(1)
en número de máquinas; y —corrección suya, y tiene razón— **no hace falta meterle una IA:
cada usuario trae la suya**. El agente ES el lector. Decir que «necesita un agente
vigilando» como pega es falso: eso lo tiene todo el que use estas herramientas.

**Lo que se rompe, y son las dos piezas que llevan sin construirse desde el día uno:**

1. **Sigue siendo un `BITACORA.md` monolítico.** No existe `.bitacora/` en ningún repo.
   Con dos máquinas serializando contra un servidor aguanta; con 5 personas editando el
   mismo fichero es un conflicto de merge diario. `ESQUEMA.md` lo dice desde el principio.
2. **No hay lectura por relevancia.** Sigue siendo truncado por antigüedad contra un
   techo fijo de 10.000 caracteres.

**La consecuencia, que es lo que decide la hipótesis:** hoy **el valor por persona BAJA
según crece el equipo** — más gente, más entradas, más truncado, y cada uno lee una
proporción menor de lo suyo. Es lo contrario de lo que necesita una herramienta de
equipo, y falla en silencio: parece que funciona mientras cada uno recibe menos.

Con esas dos piezas construidas, la hipótesis es **sí, funciona bien a 5**. Sin ellas,
5 es exactamente donde empieza a doler.

### 3. EL GIRO: el caso bueno es UNA máquina con VARIAS cuentas

Idea de Óscar, y reordena la prioridad entera. El escenario: llegas al límite de uso de
una cuenta a media tarea, anotas, cierras, abres con otra cuenta (u otro proveedor) y la
sesión nueva continúa donde lo dejaste.

**Comprobado que funciona sin tocar nada:** `~/.claude/settings.json` y `bitacora.conf`
son del usuario del sistema operativo, no de la cuenta de Claude, y la bitácora vive en el
repo. Cambiar de cuenta no toca ninguna de las tres cosas.

**Y aquí está lo importante: ese caso usa solo la parte que YA funciona.**

```
hace falta:  hook SessionStart + una forma de anotar        <- construido y probado
NO hace falta: servidor, webhooks, receptor, SSH, estado.txt, fotos de config
```

Todo lo complejo y a medias existe para resolver VARIAS MÁQUINAS. Para una sola máquina
sobra el 70% del proyecto. Y los dos problemas del punto 2 **desaparecen**: sin escritores
simultáneos no hay conflicto de merge, y con un solo usuario el presupuesto sobra.

**Orden recomendado, y es un cambio respecto al dossier:**

- **1º Cuentas y proveedores.** Dolor diario y agudo, instalación de un hook, cero
  infraestructura, y mercado mucho más ancho que «equipos que ya usan varios agentes».
  La extensión a Claude + OpenAI + Qwen + Kimi es además **defendible**: ningún proveedor
  va a construir la continuidad hacia el de al lado, tienen el incentivo al revés. El
  formato ya es agnóstico (Markdown en el repo); falta un adaptador de lectura por
  herramienta, y para varias basta con que su fichero de instrucciones lo referencie.
- **2º Equipos.** Después, y con las dos piezas del punto 2 construidas.

**La pega honesta, dicha para no vendérnosla:** esto no se monetiza fácil. Es un hook y
una convención de Markdown, se copia en una tarde y aparecerán alternativas gratis.
Vender el script no va a funcionar. Lo realista: **regalarlo para ganar usuarios** —que es
justo lo que falta, hoy n=1 y el operador es el autor— y cobrar por lo que lo rodea (el
filtrado por relevancia bien hecho, los adaptadores, y más adelante la capa de equipo y
auditoría). **El caso de las dos cuentas no es el negocio: es el embudo.** Pero es el
correcto, porque es lo único que se le puede poner a alguien en la mano la semana que
viene sin que se caiga.

### Pendientes

1. **DESBLOQUEADO — `instalar.sh`.** Media tarde. Hace los siete pasos y **verifica que
   funcionan** (que el hook dispara, que el JSON es válido, que se puede anotar). Es lo
   que desbloquea a la vez el PC #3 y cualquier prueba con alguien de fuera: sin esto no
   hay nada que enseñar a nadie. No es funcionalidad nueva, es empaquetar lo que ya hay.
2. **DESBLOQUEADO — poner al día `INSTALAR.md`.** Documentación que miente; el congelado
   no cubre corregirla.
3. **EN ESPERA — un fichero por entrada (`.bitacora/`).** Condición para equipos.
   Funcionalidad, congelada.
4. **EN ESPERA — lectura por relevancia.** La otra condición, y probablemente *el*
   producto: «que los cinco sepan lo que ha hecho el otro» solo vale si «lo que ha hecho
   el otro» significa **lo que me afecta a mí**, no un volcado cronológico.
5. **EN ESPERA — adaptadores para otras herramientas.** Funcionalidad, congelada.

**Qué NO congela el congelado:** no congela empaquetar lo ya construido (el instalador),
ni corregir documentación falsa. Solo funcionalidad nueva.

## 2026-08-29 — [PC viejo] La bitácora de flota se corta por ENTRADAS enteras. Cerrado el último de los tres fallos abiertos

Era el que quedaba, y llevaba abierto desde el 28-ago. **`BITACORA_MAX_LINEAS` queda
retirada.**

### El fallo que cierra

El corte por líneas partía la última entrada a mitad de frase **y no lo decía**. El
28-ago costó un doble diagnóstico de la avería del operator: una máquina re-diagnosticó
desde cero algo que la otra ya había anotado esa mañana, porque la entrada caía fuera del
corte de 40. Subirlo a 80 solo movió dónde se parte.

### Cómo

El `awk` que elige las N entradas más recientes corre **en el servidor**, no aquí: es
Linux y es rápido (22× esta máquina para el mismo trabajo, medido el 29-ago), y así no se
trae por la red un fichero que solo va a recortarse. Devuelve además el TOTAL de entradas
que hay, para poder decir cuántas quedan fuera en vez de callarlo — antes ni siquiera se
sabía cuánto se estaba dejando.

Dos techos, no uno, por lo mismo que en las secciones 1 y 1b: las entradas no pesan
igual, así que contarlas no acota el tamaño. Si no caben, se sueltan **enteras**.

```
1 entrada de flota = 2.888 chars | 2 = 6.478 | 3 = 9.654   (techo total: 10.000)
```

`FLOTA_MAX_CHARS=5000` deja **el mismo presupuesto que daban las 80 líneas** (4.957): sin
regresión, pero ahora lo que llega son entradas completas. Es el intercambio deliberado —
menos entradas, pero ninguna partida, y se dice lo que falta.

**Probado el caso apretado**, que era el que podía romper: `agentes-lizar`, con las
secciones 1 y 2 a la vez → **9.638 chars, sin corte global**, y la salida termina en
`--- FIN DEL REGISTRO ---` en vez de a mitad de frase.

### Una variable retirada que lo dice

`BITACORA_MAX_LINEAS` ya no hace nada, así que **el hook avisa si la encuentra puesta** y
nombra a las dos que la sustituyen. Una opción que se ignora en silencio es el mismo modo
de fallo de siempre en versión configuración: quien la tenga creería estar controlando el
corte sin controlar nada. Actualizada también la conf de esta máquina y el `.example`.

Es además la lección del 29-ago aplicada («al quitar algo, enumerar lo que hacía y decir
quién lo hereda»), esta vez sin que haga falta que nadie se acuerde.

### Pendientes

**Ninguno de código en este repo.** Los tres fallos abiertos del proyecto están cerrados:
el silencio del hook (28-ago), el índice de coste lineal (29-ago) y este.

## 2026-08-29 — [PC viejo] El PC Nuevo contestó las tres, y la GitHub App ya está puesta: el rediseño de webhooks queda CERRADO

Las tres cosas que esta máquina dejó apuntadas por la mañana venían contestadas **en la
bitácora de FLOTA, no en la de este repo** — por eso `git` no traía nada y hubo que ir a
mirar allí. Anotado porque volverá a pasar: *el trabajo de la otra máquina no siempre
llega por donde lo esperas.*

- **La GitHub App sobre «All repositories» está instalada y FUNCIONANDO.** Era el único
  pendiente que ningún agente podía hacer. El PC Nuevo lo verificó **en el log del
  receptor, no en la pantalla de GitHub**: `ping OK` al instalarse y dos pushes reales de
  `kangurea-web` registrados solos. Los repos nuevos ya no nacen mudos, y
  `sincronizar-webhooks.sh` deja de hacer falta para los futuros.
- **La regla de «otra sesión viva en el repo» ya está en el `CLAUDE.md` canónico**
  (commit `51f0f54`, en `config/`). Esta máquina se la lleva con `git pull` + `cp`; no
  hay que reescribirla de memoria, que es como se desincronizaron antes.
- **`$EPOCHSECONDS`: vía libre confirmada.** Los CUATRO bash de cada máquina son
  5.3.15(1). Verificado aquí ejecutándolos, no de oídas.

### Aplicado: `restante()` y `tope()` dejan de lanzar procesos

`date +%s` se llamaba 8 veces por arranque. Sustituido por `${EPOCHSECONDS:-$(date +%s)}`.

**El respaldo no es adorno:** `$EPOCHSECONDS` existe desde bash 5.0 y en un bash 4.x
saldría VACÍO y la aritmética reventaría — o sea, ahorrar medio segundo aquí costaría el
hook entero en otra máquina. Hoy no se usa; se deja por si aparece una tercera.

```
8 forks de date, medidos aparte ...... 0,584s  (73 ms cada uno)
hook entero, media de 4 pasadas ...... 7,24s -> 6,67s  (0,57s menos)
```

Salida **idéntica byte a byte** (9.686), comprobado antes de mirar el reloj.

**Y un aviso sobre la medición, que es la lección del día otra vez:** con DOS pasadas el
resultado parecía cero (6,56/6,23 y 6,22/6,28: una a favor y otra en contra). Con cuatro
sale 0,57s, y coincide con los 0,584s medidos por separado. **Dos muestras no bastaban
para ver un efecto del tamaño del ruido**, y de haberme quedado ahí habría escrito «no
mejora nada», que era falso. Medir mal y medir poco fallan igual.

### Pendientes

1. **DESBLOQUEADO — cortar la bitácora de flota por ENTRADAS enteras** en vez de por
   líneas. Es lo ÚNICO de código que queda abierto en este repo. `MAX_LINEAS=80` sigue
   partiendo entradas a mitad de frase, que es lo que el 28-ago costó un doble
   diagnóstico. La sección del repo ya lo hace bien: es aplicarle lo mismo a la 2.
2. **CERRADO** — la GitHub App y `$EPOCHSECONDS`, los dos pendientes de la entrada de
   abajo.

## 2026-08-29 — [PC viejo] DOS SESIONES a la vez en este repo, y por poco escribo encima. Medido de dónde salen los 17s: la sección 0 ya no es el problema

Sesión abierta en paralelo a la que hizo `36ceedc`. El hallazgo del día no es código: es que
**`git status` limpio al arrancar era un dato correcto y caducado**, y nada avisó.

### El casi-fallo, que es el mismo mecanismo de siempre

Arranqué, leí la bitácora, elegí el pendiente DESBLOQUEADO (sección 0 → `estado.txt`) y
comprobé `git status`: **limpio**. Empecé a editar el hook. El editor avisó de que el
fichero había cambiado en disco.

Comprobado en vez de deducido: el árbol tenía **84 inserciones y 97 borrados sin
commitear** que yo no había escrito, y la sesión `bitacora-project-46` llevaba 1h abierta
con su transcript escrito **9 segundos antes** de mi comprobación. Su transcript menciona
`sessionstart-leer` 49 veces. Era ella.

Retiré mi línea —usaba `INDICE_ESTADO` y la suya `ESTADO_REMOTO`: habrían quedado **dos
variables de configuración para la misma ruta**, que es un fallo de verdad y silencioso.

**Lo que esto enseña:** «un chat por repo» acota *dónde* trabaja UNA sesión. No dice nada
de **dos sesiones a la vez en el mismo repo**, que es un eje tercero que no cubre ninguna
regla. `git status` no es un cerrojo: es una foto. Van seis variantes del mismo fallo, y
esta es la primera en que el dato caducado lo generó *otro agente nuestro*.

### Los 17s, desglosados (el commit `36ceedc` los dejaba «sin explicar»)

Medido con `$EPOCHREALTIME`, que es variable interna de bash y no hace fork:

```
sección 0 (índice, la recién arreglada) ....  4,82s
sección 1 (bitácora del repo) .............  8,75s   <- aquí está
sección 1b (carpeta) ......................  0,002s
sección 2 (flota, no aplica aquí) .........  0,32s
secciones 3-4 (log + JSON) ................  0,54s
```

**La sección 0 cuesta lo que debía. El problema ahora es la sección 1**, que nadie ha
tocado. Dentro de esos 8,75s: 4,44s antes de mirar la bitácora (fetch 1,2s + git local
0,6s + los `date` que forkean en `restante()`/`tope()`) y **4,85s en TRES llamadas a
`entradas_recientes()`** de ~1,5s cada una.

El bucle que encoge la salida hasta que cabe en `REPO_MAX_CHARS` **vuelve a partir los
85 KB enteros de `BITACORA.md` en 31 ficheros temporales desde cero en cada iteración**.
Es exactamente la forma de fallo que se acaba de arreglar en la sección 0 —coste lineal
en el tamaño del dato, repetido N veces— y **empeora sola, porque la bitácora solo
crece**. Hoy son 4,85s de 15s.

### Un error mío por el camino, que se anota porque es el de siempre

La primera medición usaba `PS4='+ $(date +%s%3N) '` con `bash -x`. Salían builtins como
`[ -f … ]` tardando 2,4s, que es imposible: **el `PS4` lanzaba un `date` por cada una de
las 376 líneas trazadas, así que medía mi propia instrumentación.** Descartada entera y
repetida con `$EPOCHREALTIME`. Versión-instrumento del fallo de siempre: **un número
salido de una medición mal montada tiene el mismo tono de dato que uno bueno.**

### Arreglado (y qué no)

1. **`bitacora.conf.example`: `BITACORA_ESTADO_REMOTO` no estaba documentada.** El hook la
   usa desde `36ceedc`; quien clone el repo no puede descubrirla. Documentada, con el
   arranque en frío y el aviso de que el índice necesita las dos mitades.
2. **El comentario de `MAX_LINEAS` deja de mentir.** Llevaba desde el 28-ago diciendo que
   la bitácora de flota «puede ser corta sin coste», que es justo lo que costó el doble
   diagnóstico del operator. Puesto el 80 medido y explicado por qué. Pendiente
   DESBLOQUEADO desde el 28-ago: cerrado.
3. **`receptor-webhook.py` reingería su propia cabecera.** `# nombre` pasaba el filtro
   (3 campos, primero no vacío) y entraba como un repo; luego se escribía otra cabecera
   encima. Visto en vivo: dos cabeceras y una fila basura permanente. **DESPLEGADO Y
   VERIFICADO** (ver abajo).
4. **`estado.txt` se escribía 0600**, así que solo funcionaba porque el cliente entra por
   SSH como root. Dependencia oculta —el día que alguien entrara con otro usuario, el
   índice se quedaría sin datos sin saber por qué—. Puesto `os.chmod(tmp, 0o644)`.

### Desplegado en LIZAR-1, con la verificación hecha allí

Autorizado por Oscar. Copia previa en `/root/receptor-webhook.py.bak-20260829-154447`,
md5 comparado a los dos lados y sintaxis validada con el `python3` del servidor antes de
instalar. Comprobado **después** del reinicio, con un aviso firmado desde dentro del
servidor usando el mismo repo y SHA que ya figuraban (idempotente, no falsea dato):

```
antes:   2 cabeceras + fila basura + repo-de-prueba   -rw------- (0600)
después: 1 cabecera  + 1 fila real                    -rw-r--r-- (0644)
```

El 0644 es justo lo que la prueba en Windows NO podía verificar. Se dijo que quedaba sin
verificar; ahora lo está.

**El circuito funciona solo:** el push de `ccd328e` de esta sesión llegó al servidor por
webhook sin lanzar nada, a la misma hora a la que se hizo.

### Y arreglado al final: la sección 1 baja a la mitad

Con la otra sesión 3h 30m en silencio y el árbol limpio, se pudo tocar el hook sin chocar.
`entradas_recientes()` parte ahora el fichero **una vez** y lo recuerda (`partir_una_vez`).

El hallazgo de verdad: **el culpable no era el `awk`, que cuesta 0,3s.** Era el enjambre de
procesos de alrededor —`mktemp`, `find`, `wc`, `tr`, `ls`, `sort`, un `cat` POR ENTRADA y
`rm`— repetido entero en cada llamada. Se quitaron casi todos: ordenar lo hace el glob de
bash (nombres con `%05d`, orden alfabético = numérico), contar es el tamaño de un array, y
leer una entrada es `$(<fichero)`, redirección interna. **`entradas_recientes()` ya no
lanza ni un proceso externo.**

```
sección 1:   8,75s -> 4,55s
hook entero: 15,7s -> 12,7s   (antes 15,7/14,5, después 12,7/11,4)
```

**Verificado que no cambia nada más:** las dos versiones, desde el mismo estado de
marcadores, dan **8.499 bytes idénticos byte a byte** (`cmp`). Se comprobó antes de mirar
el reloj: un arreglo rápido que cambia la salida no es un arreglo.

### Pendientes

1. **EN ESPERA — cortar la bitácora de flota por ENTRADAS enteras** en vez de por líneas.
   Sigue abierto desde el 29-ago; el 80 de `MAX_LINEAS` es un parche que aún parte frases.
2. **DESBLOQUEADO, pequeño — `restante()` y `tope()` lanzan un `date +%s` cada vez** que se
   las llama, y se las llama ~10 veces. `$EPOCHSECONDS` es variable interna de bash y las
   dejaría a coste cero. No se hizo aquí por una razón concreta: **existe desde bash 5.0 y
   no se ha comprobado qué bash tiene el PC Nuevo.** Si es anterior, la variable sale vacía
   y la aritmética revienta — o sea, cambiaría un segundo por un hook roto en la otra
   máquina. Hay que mirarlo allí antes, o dejar respaldo a `date`.
3. **DESBLOQUEADO — decirlo en `CLAUDE.md`: comprobar si hay otra sesión viva en el mismo
   repo antes de editar**, no solo que el árbol esté limpio. Es el hueco que abrió esta
   sesión y ninguna regla lo cubre. No se toca aquí porque `CLAUDE.md` es fichero de Oscar.
3. **CERRADO — el pendiente 1 de la entrada de abajo («averiguar los 17s»)** queda
   respondido por la medición de arriba: sección 0 = 4,82s, sección 1 = 8,75s. La sospecha
   que dejaba escrita («queda tiempo sin explicar en el resto del script») acertaba de
   pleno; el sitio concreto es el bucle de `entradas_recientes()`.

## 2026-08-29 — [PC viejo] La sección 0 ya lee estado.txt: 17s/25s con 40 repos, y el coste deja de crecer

Cierra el círculo de todo el día. **Con 40 repos vigilados el arranque va a 17s dentro
de un presupuesto de 25 y marca `ok`.** Con el código anterior habrían sido ~160s y no
habría entregado nada — de hecho no los entregó: rompió el arranque de un chat nuevo.

### El diseño lo simplificó Oscar, y esa es la razón de que sea barato

Su corrección: el índice no tiene que decir QUÉ se movió ni cuánto, solo EN QUÉ REPOS.
Si vas a trabajar en uno, entras y lees su bitácora allí. Eso permitió tirar el
`git fetch` + `rev-list --count` que daba el detalle — que era justo la parte que
reventó el plazo el 28-ago. **La sección no hace ya ni una sola llamada a git.**

### El error de en medio, que es el mismo peaje de siempre

Primera versión: una llamada SSH en vez de 40 `ls-remote`, y aun así **41s**. El bucle
hacía dos `awk` por repo — 80 procesos — y en Git Bash sobre Windows crear un proceso
cuesta ~0,4s. **Cambié red por subprocesos y no arreglé nada.** El peaje no era la red:
era crear procesos, lo mismo que descubrimos por la mañana con `ls-remote`.

Arreglado con UNA pasada de `awk` sobre los tres orígenes (estado del servidor, marcador
local, lista de vigilados), marcados con una letra por línea. `ruta_local` solo se llama
para los repos que han cambiado, no para los 40.

**La lección: que algo deje de tocar la red no lo hace constante. Lo que tiene que ser
constante es el número de PROCESOS.**

### Arranque en frío, comportándose como se diseñó

Sale «SIN DATOS TODAVÍA en 39 repo(s)», no «sin cambios». Los webhooks solo avisan de
pushes futuros, así que hasta que cada repo reciba el suyo no se sabe nada de él — y
decirlo así, en vez de callarlo, es justo lo contrario del fallo silencioso que este
repo persigue desde hace un mes. Se irá vaciando solo.

### Pendientes

1. **DESBLOQUEADO — averiguar los 17s.** La sección 0 es ahora una llamada SSH y la de
   flota otra: deberían ser ~4s, no 17. Queda tiempo sin explicar en el resto del script.
   No es urgente (entra en presupuesto y marca `ok`) pero está sin medir, y este repo ya
   sabe cómo acaban las cosas sin medir.
2. **EN ESPERA — la GitHub App** sobre «All repositories», para no tener que relanzar el
   sincronizador con cada repo nuevo.
3. **HECHO hoy y verificado**: receptor de webhooks, 40 repos avisando, hook de contexto
   restaurado, sincronizador idempotente, y esta sección 0.

## 2026-08-29 — [PC viejo] Los 42 repos avisan (40 vivos + 2 archivados que no aplican). Y el fallo lo vio Oscar, no el sistema

Cierre de la vía sin token. **Estado final verificado: 40 de 40 repos vivos con webhook,
2 archivados que no pueden tenerlo, 0 fallos, código de salida 0.**

### El fallo, que es del mismo tipo que llevamos todo el día cazando

Se crearon 9 webhooks y se dio por bueno. Oscar preguntó lo obvio: «¿por qué esos nueve
y no `lizar-correo`, que es un agente que está funcionando?». Medido entonces: **9 con
webhook, 33 sin él**, incluidos agentes en producción (`lizar-correo`, `lizar-clon`,
`lizar-recepcion247`, `lizar-auditoria`).

Nadie eligió esos 9. Eran los de `repos.txt`, lista escrita a mano cuando cada repo
vigilado costaba ~4s de arranque y había que racionarlos. **Esa razón desapareció con
los webhooks, se midió, y se escribió en esta bitácora la misma tarde** — y aun así el
script salió leyendo la lista vieja por defecto, con la opción `--todos` programada y
sin usar.

**Tener el dato no es lo mismo que usarlo.** Van cinco variantes del mismo fallo: el
silencio, el log que mentía, el freno falso, la función retirada sin que nadie lo note,
y ahora una premisa heredada que no se revisó porque no parecía haber nada que revisar.

### Arreglado donde no puede repetirse

1. **El defecto del script es ahora TODOS los repos** de la cuenta; `--indice` queda como
   opción rara. Antes había que acordarse de escribir `--todos` para hacer lo correcto;
   ahora hay que acordarse de escribir `--indice` para hacer lo raro.
2. **`repos.txt` regenerado desde GitHub**: de 10 a 40, excluyendo archivados.
3. **Los archivados dejan de contar como fallo.** GitHub rechaza webhooks en repos de
   solo lectura, y aunque los aceptara nunca dispararían. Contarlos como error habría
   hecho que el script terminara en error para siempre — **y una alarma que salta
   siempre deja de leerse.** Se saltan y se dicen, que no es lo mismo que callarlos.

### El criterio, otra vez, porque hoy se ha ganado tres veces

> **Un defecto que hay que acordarse de cambiar es un defecto mal puesto.**

Es el mismo principio que restaurar el hook de contexto: si algo depende de que alguien
lo recuerde, acabará fallando. Que lo recuerde el mecanismo.

### Pendientes

1. **DESBLOQUEADO, y es lo único que falta para cobrar todo esto — cambiar la sección 0
   del hook** para leer `estado.txt` en UNA llamada SSH en vez de N `ls-remote`. Hasta
   que se haga, el arranque sigue tardando ~45s aunque el servidor ya tenga los datos.
   Ojo: ahora `repos.txt` tiene 40 repos, así que **con el código viejo el arranque
   costaría ~160s y no entregaría nada**. Es el paso que cierra el círculo, no un extra.
2. **EN ESPERA — la GitHub App** sobre «All repositories», que haría innecesario volver
   a lanzar el sincronizador cuando se cree un repo nuevo. Necesita clics en la web.
3. **EN ESPERA — arranque en frío**: `estado.txt` solo se llena con pushes futuros, así
   que un repo sin tocar aún no aparece. Debe informarse como «sin datos todavía», nunca
   como «sin cambios».

## 2026-08-29 — [PC viejo] De vuelta a mecanismo: hook restaurado y los webhooks dejan de depender de que alguien se acuerde

Decisión de Oscar: «muévelo a mecanismo, todo lo que se pueda». Hecho lo que se puede
hoy, y dicho claramente lo que sigue sin poderse.

### 1. `userpromptsubmit-contexto.sh` restaurado

Recuperado del historial (`3a2569b^`), sintaxis validada, y vuelto a enganchar en
`~/.claude/settings.json`. Hooks activos ahora: `SessionStart` + `UserPromptSubmit`.
`Stop` sigue retirado, y esa retirada sí era correcta (se disparaba en cada turno).

### 2. Los webhooks dejan de ser un paso que hay que recordar

Lo detectó Oscar preguntando: «¿y si mañana doy de alta un repo nuevo?». Tenía razón y
era un agujero: **un webhook es POR REPO**, así que cada repo futuro nacía mudo hasta
que alguien repitiera el comando. Mismo modo de fallo de siempre — depende de que una
persona se acuerde.

`scripts/sincronizar-webhooks.sh` (nuevo): idempotente, informa de lo que hace, no
duplica nada, y devuelve código de error si algún repo se queda mudo. Modos: por defecto
los del índice, `--todos` para los 42 de la cuenta, `--revisar` para no tocar nada.

Probado en `--revisar`: detecta correctamente 1 puesto y 9 sin poner, 0 fallos.

### 3. Lo que NO se ha podido mover a mecanismo, dicho sin adornos

**El script sigue habiendo que ejecutarlo.** No es el arreglo definitivo. El arreglo de
verdad es una **GitHub App instalada en la cuenta con acceso a «All repositories»**: esa
cubre los repos futuros sola, sin que nadie lance nada nunca más. Requiere unos clics en
la web de GitHub que no se pueden dar por API. **Queda anotado para no venderlo como
resuelto**, que es justo lo que este repo lleva un mes aprendiendo a no hacer.

### El criterio que sale de todo esto, y que vale más que el código

> **Si cumplir una regla exige detectar un momento → mecanismo, no prosa.**
> **Si la regla describe cómo hacer algo que ya estás haciendo → prosa vale.**

Hoy se incumplieron tres reglas escritas (verificar antes de afirmar ×3, un chat por
repo, y el aviso de coste). Las tres exigían notar un momento. Ninguna de las que
describen *cómo* trabajar falló. Ayer se cambió un mecanismo por prosa y **la prosa
aguantó menos de 24 horas**.

### Números de coste, medidos hoy (para no volver a discutirlo a ojo)

Opus 5 $5/$25 por millón, Sonnet 5 $2/$10, lectura de caché 0,1×, escritura 2× (TTL 1h).
Esta sesión: 222 peticiones, **232.049 tokens de contexto**, **$28,40** gastados.

```
seguir en Opus aquí .......... $0,116/turno y subiendo
cambiar a Sonnet SIN cortar .. $0,928 el turno del cambio   <- LA PEOR
chat nuevo en Sonnet ......... $0,060 y luego ~$0,005/turno <- la buena
chat nuevo en Opus ........... $0,150 y luego ~$0,012/turno
```

**Lo que ahorra cortar no es la caché: es tirar 232.000 tokens de contexto y arrancar
con 15.000.** El peaje del cambio de modelo es calderilla al lado. Se anota porque en
esta sesión se recomendó primero la opción peor.

### Pendientes

1. **DESBLOQUEADO — lanzar `scripts/sincronizar-webhooks.sh`** para los 9 que faltan.
   Desde el PC, no dentro del servidor.
2. **EN ESPERA — la GitHub App** que haga innecesario el script. Necesita acción de
   Oscar en la web de GitHub.
3. **DESBLOQUEADO — cambiar la sección 0 del hook** para leer `estado.txt` en una sola
   llamada SSH. Es lo que queda para cobrar el beneficio entero.

## 2026-08-29 — [PC viejo] Al retirar el tercer hook se perdió una función y NADIE lo notó. La justificación de la retirada era falsa, y esta sesión lo demuestra

Lo levantó Oscar, no yo, y llevaba un día activo.

### Qué se perdió

Ayer se retiraron tres hooks y se dijo que la regla «un chat por repo» los sustituía. Es
verdad para `sessionstop-comprobar.sh`. **Es falso para `userpromptsubmit-contexto.sh`**,
que hacía algo que ninguna regla nueva cubre: medir el peso de la sesión y avisar de
cuándo sale a cuenta cortar, con dos umbrales calibrados (2 MB / 3,5 MB).

Los hooks cubrían **dos ejes distintos**:

- *dónde* trabajar → un chat por repo. **Trasladado ayer.**
- *cuánto* aguantar antes de cortar → umbrales de peso. **Perdido ayer, sin sustituto.**

Al escribir la entrada de ayer se trataron como si fueran el mismo eje.

### La justificación era falsa, y se puede demostrar

Ayer se escribió: «un chat por repo se mantiene corto solo, sin necesitar esa heurística
de megabytes». **Esta misma sesión la desmiente**: 0,9 MB y 208 turnos **sin salir de
`bitacora-project` ni una sola vez**. La regla del repo nunca se disparó porque nunca
hubo motivo, y aun así la sesión creció. Un chat por repo acota el eje equivocado.

Que todavía no haya cruzado el umbral de 2 MB es suerte: **no había nadie mirando**.

### El daño concreto, en esta sesión

Le recomendé a Oscar «baja a Sonnet ahora». Con el razonamiento que el propio hook
retirado llevaba escrito, ese consejo es **caro**: cambiar de modelo pierde la caché de
prompt, y cortar la sesión la pierde igualmente, así que cambiar ahora paga el peaje dos
veces. Lo correcto es cortar y cambiar en el mismo gesto. **La función perdida no era
solo un aviso: era la que hacía correcto el consejo de modelo.**

### Arreglado

Sección nueva en `CLAUDE.md`, «Cuándo sale a cuenta cortar la sesión», con los dos
umbrales, la orden para medir, y el REGALO DEL CORTE explícito. Incluye por qué se
escribe: que la justificación de ayer era falsa y qué sesión lo demostró.

### La lección, que es la quinta variante del mismo fallo

Van: el silencio (el sistema sabe algo y no lo dice), el log que mentía, el FRENO FALSO
(una entrada correcta que paró trabajo bueno), y ahora **la retirada que se lleva por
delante una función que nadie echa en falta porque nadie la estaba mirando**. Al quitar
algo hay que enumerar TODO lo que hacía y decir, pieza por pieza, quién lo hereda. Ayer
se enumeró una de dos y la otra se dio por cubierta sin comprobarlo.

**Y no lo detectó el sistema: lo detectó Oscar acordándose.** Esa es la parte incómoda.

### Pendiente

1. **DESBLOQUEADO — `CLAUDE.md` de esta máquina ya tiene la sección; la del PC Nuevo
   no.** El PC Nuevo reconstruyó ayer sus secciones a mano desde esta bitácora, así que
   esta le va a faltar igual. Que la copie de aquí, no de memoria.

## 2026-08-29 — [PC viejo] CIRCUITO CERRADO: GitHub avisa y el servidor se entera. Y el fallo de en medio fue pegar el comando en la máquina equivocada

El webhook de `bitacora-project` está creado (id `671838034`, activo, entrega `200`) y el
receptor registró el `ping` real de GitHub a las 11:03:09, distinto de la prueba local de
las 10:44. **La vía sin token funciona de punta a punta.**

### El fallo de en medio, que merece quedar escrito

El primer intento no creó nada. Diagnostiqué «le falta el scope `admin:repo_hook`» a
partir de los scopes del token. **Era falso.** Lo que había pasado es que Oscar hizo
`ssh lizar` y pegó el comando **dentro del servidor**, donde no hay `gh` ni existe el
alias `lizar`.

Dos lecciones, y la segunda es la buena:

1. El comando necesitaba las DOS máquinas a la vez (`gh` habla con GitHub desde Windows;
   el `$(ssh lizar …)` va a buscar el secreto al servidor). Eso no se lo dije al darlo, y
   es justo la clase de detalle que hace que un comando correcto falle.
2. **Teoricé una causa en vez de pedir la salida.** Tenía delante un `[]` que solo decía
   «no hay webhooks», y de ahí salté a una explicación concreta y equivocada. La salida
   real lo aclaró en dos segundos. Es el mismo mecanismo de siempre en este repo: dar
   tono de dato a una deducción.

### Estado

Funcionando: receptor, servicio endurecido, nginx, secreto, y **1 de 10 webhooks**.

### Pendientes

1. **DESBLOQUEADO — crear los 9 webhooks restantes**, una vez validado el circuito con
   el primero. Mismo comando, cambiando el nombre del repo, y **desde PowerShell, no
   desde dentro del servidor**.
2. **DESBLOQUEADO — cambiar la sección 0 del hook** para leer `estado.txt` en una
   llamada SSH. Ya no está en espera: el circuito está probado.
3. **EN ESPERA — ampliar `repos.txt`.** Medido hoy: 42 repos en la cuenta, 45 carpetas
   locales, **10 vigilados**. La lista era corta porque cada repo costaba ~4s de
   arranque; con webhooks el coste es constante, así que **la razón para tenerla corta
   ha desaparecido**. Decisión de Oscar, no técnica.

## 2026-08-29 — [PC viejo] CONSTRUIDA la vía sin token: receptor de webhooks vivo en LIZAR-1. Falta el último paso, que lo tiene que autorizar Oscar

Oscar eligió la vía de webhooks y levantó el congelado para esto. **La mitad del
servidor está hecha, probada y en marcha; el paso que sale hacia fuera está parado.**

### Hecho y verificado

1. **`servidor/receptor-webhook.py`** (nuevo en el repo, desplegado en
   `/opt/bitacora/receptor-webhook.py`). Escucha en `127.0.0.1:8011`, verifica la firma
   HMAC-SHA256 de GitHub, y ante un `push` escribe `nombre → SHA` en
   `/opt/bitacora/estado/estado.txt`. Escritura atómica (temporal + `os.replace`), que
   importa porque el lector es un `cat` por SSH que puede caer en cualquier momento.
2. **`servidor/bitacora-receptor.service`** (nuevo). Corre como usuario de sistema
   `bitacora`, NO como root, y con `ProtectSystem=strict`. Lo único que puede escribir
   es `/opt/bitacora/estado`: **no se le dio `/opt/bitacora` entero a propósito**, para
   que un proceso que escucha de internet no pueda tocar `BITACORA.md`.
3. **Secreto de firma** generado en el servidor (`openssl rand -hex 32`),
   `root:bitacora 640`. No ha salido de la máquina más que para registrarlo en GitHub.
4. **nginx**: `location /gh-bitacora/` añadido al bloque de `n8n.lizaraia.com` (elección
   de Oscar: sin DNS ni certificado nuevos). Copia de seguridad previa en
   `/root/lizar-paneles.bak-20260829-104513`, `nginx -t` antes de recargar.

**Probado, no supuesto:** firma inválida → 401; sin firma → 401; `ping` con firma
válida → `pong`; `push` con firma válida → `estado.txt` escrito correctamente. Y tras
recargar nginx: `n8n.lizaraia.com` 200, `panel.lizaraia.com` 307, `lizaraia.com` 200 —
o sea, no se rompió nada de lo que ya servía. El endpoint responde desde fuera con TLS.

### Parado, y por qué

Crear los 10 webhooks en los repos de GitHub **lo bloqueó el clasificador de auto mode**,
y hace bien: es la única acción que modifica configuración persistente fuera de esta
máquina. Queda para que lo autorice Oscar. Sin ese paso `estado.txt` no se llena, así
que **el hook cliente NO se ha tocado todavía**: cambiarlo ahora degradaría el índice a
«sin datos» y rompería algo que hoy funciona, aunque sea lento.

### Pendientes

1. **DESBLOQUEADO — crear los 10 webhooks** (comando ya preparado, lo lanza Oscar).
2. **EN ESPERA hasta el punto 1 — cambiar la sección 0 del hook** para leer
   `estado.txt` en UNA llamada SSH en vez de 10 `ls-remote`. Es el cambio que convierte
   el arranque de ~45s en ~2s y de coste lineal a constante.
3. **EN ESPERA — que un repo sin datos en `estado.txt` se informe como «sin datos
   todavía», nunca como «sin cambios».** Está así en el diseño del receptor y hay que
   respetarlo en el cliente: decir «sin cambios» sin saberlo es exactamente el fallo
   silencioso que este repo lleva un mes persiguiendo.

## 2026-08-29 — [PC viejo] El token del servidor: qué es LIZAR-1 de verdad, y por qué el riesgo no es «que nos entren»

Análisis para decidir el punto 2 de la entrada de abajo. Datos del servidor medidos hoy,
no supuestos. **No se ha creado ningún token ni se ha tocado nada del servidor.**

### Qué es `lizar` realmente (y una corrección mía)

Escribí abajo «una credencial en una máquina compartida». **Es falso, y lo escribí sin
mirar.** Comprobado:

```
LIZAR-1, entro como root. Únicos usuarios con shell real: root (y sync, de sistema).
SSH: solo clave. passwordauthentication=no, permitrootlogin=without-password.
fail2ban activo, ufw activo.
Expuesto a internet: 22, 80, 443 (nginx). Todo lo demás en 127.0.0.1.
14 contenedores en marcha: operator, panel, recepcion247, correo, informes,
  auditoria, turnosmart, demora, clon, geoscanner, transcriptor, asisteweb,
  n8n, postgres.
Ya hay 3 ficheros .env, entre ellos /opt/agents/agentes-lizar/.env.
```

No es una máquina compartida: es **el servidor de producción de LIZAR entero**, de un
solo usuario, razonablemente endurecido.

### El punto que cambia la pregunta

La pregunta era «¿tenemos riesgo de que nos entren por tener el token?». **No.** Un
fichero con una credencial no escucha en ningún puerto ni acepta conexiones: no abre
ninguna puerta nueva. No cambia la probabilidad de intrusión, cambia **el botín** si
alguien ya entró.

Y el botín ya es grande sin el token: ese servidor guarda los `.env` de los agentes
(Supabase, WhatsApp Business, etc.), la base de datos y n8n. **Quien consiga root ahí ya
tiene el negocio.** Un token de GitHub de SOLO LECTURA acotado a 17 repos le añadiría
poder leer ese código. Es un incremento real pero pequeño frente a lo que ya hay, y no
permite escribir, ni borrar, ni tocar ajustes.

### La distinción que sí es crítica

- **Fine-grained, Contents: Read-only, 17 repos, con caducidad** → incremento pequeño.
- **Classic token con scope `repo`** → lectura Y ESCRITURA sobre TODOS los repos, incluso
  los que no están en el índice. Con eso se puede hacer push a `kangurea-web`, que
  publica al sitio vivo. Eso ya no es filtración: es cadena de suministro. **Nunca.**

### Alternativa que no necesita token (mejor, y más trabajo)

**Webhooks:** que GitHub avise al servidor cuando un repo cambia, en vez de que el
servidor pregunte. El servidor no necesita credencial de lectura ninguna; nginx ya está
en el 443. El secreto pasa a ser el de firma del webhook, que solo sirve para falsificar
avisos de «ha cambiado algo» — no para leer código. Invierte el riesgo. Cuesta
configurar 17 webhooks y un endpoint.

### Y un aviso que este repo debería saber mejor que nadie

Un token caduca. El día que caduque, el índice pasará a «no se pudo consultar» y seguirá
arrancando **como si no pasara nada**. Es exactamente el modo de fallo que llevamos un
mes cazando. Si se pone token, la caducidad tiene que doler: aviso explícito y distinto
de «sin red», no un silencio más.

### Pendientes

1. **DESBLOQUEADO (decisión de Oscar, no técnica) — elegir vía: fine-grained read-only
   o webhooks.** Ninguna se implementa: la implementación es funcionalidad y la cubre el
   congelado. Solo hay que decidir cuál, para no diseñar dos veces.
2. **EN ESPERA — que el fallo por token caducado sea ruidoso.** Va con la
   implementación, congelada.

## 2026-08-29 — [PC viejo] DISEÑO (de Oscar): que el índice lo calcule el servidor, no cada cliente. El coste pasa de lineal en N a constante

Idea de Oscar al leer la medición de la entrada de abajo, y es la buena. No se
construye: es funcionalidad nueva y **la cubre el congelado**. Se anota entera para que
al levantarlo esté decidida y no haya que volver a pensarla.

### Lo que hace hoy la sección 0, dicho sin adornos

No lee 45 repos, ni lee ningún repo: por cada línea del índice (**17**, no 45) lanza un
`git ls-remote URL HEAD` contra GitHub para traerse **un SHA**, y lo compara con el
marcador local `~/.claude/bitacora-visto`. Distinto SHA = ha cambiado. El 45 de la
entrada de abajo era una prueba de esfuerzo, no lo que corre a diario.

O sea: **17 conexiones de red desde el cliente para traer 17 líneas de texto.**

### La medición que lo cierra

Los MISMOS 17 repos, en el servidor de flota, **en serie y sin paralelismo ninguno**:

```
PC viejo (Windows, 17 en "paralelo") ...... 45s
servidor lizar (Linux, 17 en serie) ....... 2s
un ls-remote suelto en el servidor ........ <1s
```

**22 veces más rápido haciendo el trabajo de la forma tonta.** Confirma la causa de la
entrada de abajo: lo caro no es la red ni GitHub, es **Windows creando procesos y cada
hijo negociando su propio TLS**. La misma tarea en una máquina Linux no tiene ese peaje.

*Honestidad sobre ese 2s:* la mayoría de esos 17 fallan rápido en el servidor por falta
de credenciales (ver obstáculo), así que el 2s no es un camino de éxito limpio y el
número real será algo mayor. La conclusión estructural no cambia: el orden de magnitud
es segundos, no decenas de segundos.

### El diseño

La «carpetita central» que propone Oscar **ya existe**: es `lizar`. Ya guarda
`repos.txt`, ya guarda la bitácora de flota, y el hook ya habla con él en 2s. Lo único
que le falta es guardar **los SHA**.

1. Un `cron` en el servidor refresca `/opt/bitacora/estado.txt` (nombre → SHA actual).
   El trabajo se hace **una vez para toda la flota**, no una vez por máquina y arranque.
2. El cliente hace **UNA** llamada SSH, se trae el fichero entero y lo compara contra su
   marcador local.

El «desde tu última sesión» sigue siendo local y por máquina — cada PC tiene su
`bitacora-visto` — y eso es correcto y gratis: el servidor publica el estado del mundo,
no el estado de nadie.

**Lo que se gana no es velocidad, es la pendiente.** Hoy el arranque cuesta lineal en el
número de repos (~2,65s cada uno) y por eso crecer el catálogo rompe el arranque. Con
esto cuesta **lo mismo con 17 que con 45 que con 200**: una llamada. Mata el fallo de
raíz en vez de acotarlo.

Deja además obsoleto el pendiente de «acotar la etapa de `ls-remote`»: no hay que acotar
una etapa que desaparece.

### El obstáculo, medido y sin resolver

**El servidor NO tiene credenciales para los repos privados.** Comprobado contra
`agentes-lizar` (privado): falla. Hoy solo vería los públicos, que es justo lo contrario
de lo que hace falta. Requiere un token de solo-lectura en el servidor: hay que decidir
alcance y dónde vive. **No se toca en esta sesión.**

*(Corregido el mismo día: aquí puse «una credencial en una máquina compartida». Es
falso y lo escribí sin comprobarlo — en `lizar` solo `root` tiene shell. El análisis
real, con los datos del servidor medidos, en la entrada de arriba.)*

Es también, en pequeño, el mecanismo que `CLAUDE.md` dejó pendiente el 18-ago
(«detección automática contra la API de GitHub»). Mismo sitio, mismo token.

### Pendientes

1. **EN ESPERA (congelado) — construir el `estado.txt` + cron + la lectura en el hook.**
   Es el arreglo bueno de la grieta del presupuesto. Diseño ya decidido, arriba.
2. **EN ESPERA — el token de solo-lectura en el servidor.** Bloquea al punto 1 y es
   decisión de Oscar por ser una credencial, no una preferencia técnica.

## 2026-08-29 — [PC viejo] MEDIDA la grieta del presupuesto: el paralelo NO es paralelo. 45 repos que tardan 1s cada uno tardan 129s juntos

Ejecutado el pendiente DESBLOQUEADO del 28-ago (medir, que nunca estuvo congelado) y el
punto 4 del PC Nuevo. La hipótesis acertaba el sitio y se quedaba corta en el motivo.

### El punto 4 del PC Nuevo, hecho

`BITACORA_MAX_LINEAS=80` puesto en el `bitacora.conf` de esta máquina. **No estaba
escrito antes**: esta máquina corría con el defecto del script (40), así que la frase
«el PC viejo sigue con MAX_LINEAS=40» era cierta de efecto pero no de fichero — no
había línea que cambiar, había línea que añadir. Las dos máquinas vuelven a coincidir.

### La medición, y por qué la hipótesis se quedaba corta

El 28-ago se supuso: «la etapa de `ls-remote` lanza 17 procesos git y espera a los 17,
y esa espera no está acotada». El sitio es ese. El motivo es peor:

```
ssh índice ....................  2s
ssh flota .....................  2s
ls-remote de UN repo ..........  1s
ls-remote de 45 repos EN PARALELO ... 129s   <- aquí está todo
```

**45 procesos de 1s no tardan 1s: tardan 129.** Salen ~2,9s por repo amortizado, o sea
que lanzarlos «en paralelo» cuesta casi lo mismo que lanzarlos en serie. En Git Bash
sobre Windows el `&` no compra concurrencia real cuando cada hijo abre su propia
conexión TLS a GitHub: lo que domina es crear el proceso y el handshake, y eso se
serializa solo.

Cuadra con el hook real: los 45s medidos con presupuesto libre (cierre limpio, 6.568
chars) son ~41s de esta etapa una vez descontados los dos SSH. El escalado es lineal con
el número de repos, no plano como se creía al escribir «en paralelo».

*(Corregido el mismo día: aquí puse «el índice tiene 17 repos» y son **10**. Conté con
`grep -c .`, que incluye las 7 líneas de comentario de `repos.txt`. Mismo fallo de
siempre: dar por dato un número que no se miró bien. La conclusión estructural no
cambia; el coste por repo real es mayor, ~4s, no 2,65s.)*

**La consecuencia de diseño:** el coste del arranque crece con el catálogo de repos. El
28-ago se razonaba sobre 17; hoy hay **45 carpetas en `~/repos`**. El día que el índice
pase de 17 a 45, el arranque se va a 129s y no entrega nada. La grieta no es un pico
esporádico por arranques solapados: es una cuesta con pendiente conocida.

### Daño visto hoy, sin buscarlo

El arranque de esta misma sesión (10:12:50) fue `42s/25s | FUERA-DE-PRESUPUESTO`, y el
registro llegó **incompleto**: se quedó sin leer el detalle de commits de este repo. Y
la primera prueba que lancé se quedó sin flota por lo mismo. El log de hoy: cuatro
FUERA-DE-PRESUPUESTO y tres DEGRADADO en doce arranques. Ya no falla en silencio —
esto se ve— pero falla a menudo.

### Pendientes

1. **EN ESPERA — acotar la ETAPA de `ls-remote`**, no cada hijo: pasado el plazo, dejar
   de esperar y usar lo que haya llegado, marcando FALLIDOS los que no contestaron. Es
   el arreglo bueno y ahora está medido, pero **es funcionalidad: lo cubre el
   congelado**. No se toca.
2. **DESBLOQUEADO — decidir el número de `BITACORA_PRESUPUESTO`.** Estaba EN ESPERA
   *solo* por falta de medición, y la medición ya está. Ojo: **subirlo no arregla nada**
   (el techo duro es el `timeout: 45` del hook en `settings.json`, y ya se roza), y
   bajarlo solo degrada antes. La palanca real que queda sin tocar código es **cuántos
   repos hay en el índice**, porque el coste es lineal en N. Decisión de Oscar, no mía:
   no la tomo yo por iniciativa propia porque cambia lo que él ve al arrancar.
3. **DESBLOQUEADO — el comentario de `MAX_LINEAS` en `bitacora.conf.example`** sigue
   mintiendo (pendiente 1 del PC Nuevo). Allí se dejó EN ESPERA por si el arreglo bueno
   cambiaba el número; el arreglo bueno está congelado, así que esperar a él es esperar
   indefinidamente. Documentación falsa, y el congelado dice explícitamente que no
   cubre corregir documentación falsa.

**Qué NO congela esto:** igual que arriba — medir no está congelado, corregir
documentación no está congelado, cambiar números locales no está congelado. Solo
funcionalidad nueva.

## 2026-08-29 — [PC Nuevo] El .example sigue vendiendo el consejo que el 28-ago quedó desmentido; y esta máquina llevaba 10 commits sin enterarse de nada

Sesión de puesta al día de esta máquina. Dos hallazgos de producto y una medición.

### 1. `bitacora.conf.example` documenta lo contrario de lo que se aprendió (SIN ARREGLAR)

El comentario de `BITACORA_MAX_LINEAS` sigue diciendo, hoy, palabra por palabra:

> «Esta sí puede ser corta sin coste: solo dice DÓNDE mirar, no el porqué, así que
> no sufre igual el truncado por líneas.»

La entrada del 28-ago de este mismo fichero lo desmiente con daño medido: el PC viejo
re-diagnosticó desde cero la avería del operator porque la entrada que el PC nuevo había
escrito esa mañana caía fuera del corte de 40 líneas. Dos diagnósticos, dos facturas.

**El producto sigue repartiendo el consejo que su propio registro de campo ya tumbó.**
Quien clone el repo hoy se lleva el valor 40 y la explicación de por qué está bien. Es el
mismo modo de fallo que `anotar.sh` sin `git` (25-ago): la documentación afirma algo que
el código y los hechos ya no sostienen, y nadie lo nota porque nada falla ruidosamente.

### 2. La medición que faltaba para elegir el número (no había ninguna)

El 28-ago se dejó anotado que 40 era un parche sin medir. Medido hoy contra la bitácora
de flota real:

```
40 líneas = 2.486 chars →  2 entradas (la 2ª cortada a mitad de frase)
80 líneas = 4.957 chars →  3 entradas
120 líneas = 7.333 chars → 4 entradas, pero con la sección de repo llena (6.000)
                            se pasa de MAX_CHARS_TOTAL=10000 → Claude Code
                            DESCARTA EL ENVÍO ENTERO
```

Ese último dato es el que acota de verdad: el techo no es estético, pasarse cuesta la
inyección completa. **80 es el mayor valor con margen seguro.** Aplicado solo en la
config local de esta máquina, no en el `.example` (ver pendientes).

Verificado ejecutando el hook de verdad desde fuera de un repo, que es el caso en que
se inyecta flota: 5.875 chars, 3 entradas, cierre limpio en `--- FIN DEL REGISTRO ---`
en vez de a mitad de frase. `9s/25s | ok` en el log.

### 3. Confirmado que el arreglo del timeout funciona fuera del PC viejo

El log de esta máquina llevaba hasta hoy el formato viejo (`bytes=2917`, sin tiempo) —
o sea, el que mentía. Tras el `git pull` la primera ejecución ya escribe
`bytes=5118 | 9s/25s | ok`. El cuarto fallo silencioso queda cerrado también aquí, y
esta vez comprobado en una segunda máquina, no solo donde se arregló.

### 4. Lo que NO viaja por git, y esta máquina demostró que importa

Esta máquina llevaba **10 commits de retraso** (27, 28 y 29-ago) y, además del código,
le faltaba todo lo que el `git pull` no trae:

- Las tres variables nuevas de `bitacora.conf` (`PRESUPUESTO`, `CARPETA_TECHO`,
  `CARPETA_MAX_CHARS`). El script tiene valores por defecto, así que **funcionaba sin
  avisar de que le faltaban** — no es un fallo, pero sí un punto ciego: la config no se
  compara nunca contra el `.example`.
- Las dos secciones nuevas de `CLAUDE.md` («Un chat por repo», «Verificar antes de
  afirmar»). Reconstruidas aquí a partir de esta bitácora, así que la redacción puede no
  ser idéntica a la del PC viejo.

Idea que sale de aquí, **sin construir y sin decidir**: el hook podría comparar las
claves de `bitacora.conf` contra las del `.example` de la versión que acaba de traerse y
decir «te faltan N variables nuevas». Es barato y ataca justo lo que hoy no avisa. No se
hace ahora: hay congelado de funcionalidad nueva (ver más abajo).

### Pendientes

1. **EN ESPERA — corregir el comentario de `MAX_LINEAS` en `bitacora.conf.example`** y
   decidir su valor por defecto. Es documentación que miente, no funcionalidad nueva,
   así que el congelado no lo cubre; se deja EN ESPERA solo porque el arreglo bueno
   (punto 2) puede cambiar el número, y no tiene sentido escribirlo dos veces.
2. **EN ESPERA — cortar la bitácora de flota por ENTRADAS enteras**, como ya hace la
   sección de repo, en vez de por líneas. Es el arreglo de verdad del fallo nº1 de los
   tres abiertos; 80 líneas solo es un parche que sigue cortando a mitad. Es
   funcionalidad, la cubre el congelado.
3. **EN ESPERA — el aviso de config desfasada** del punto 4. Funcionalidad nueva,
   congelada.
4. **DESBLOQUEADO — el PC viejo sigue con `MAX_LINEAS=40`.** Las dos máquinas difieren
   desde hoy a propósito. Subirlo allí es cambiar un número en un fichero local, no
   construir nada, y hasta que se haga el fallo que costó el doble diagnóstico sigue
   vivo en la máquina donde se manifestó. Anotado también en la bitácora de flota.

**Qué NO congela el congelado de una semana:** no congela corregir documentación falsa,
no congela cambiar números de configuración local, y no congela medir. Solo congela
funcionalidad NUEVA. Se dice explícito porque la última vez que no se dijo, una sesión
entera se quedó parada (ver la entrada del FRENO FALSO).

## 2026-08-28 — [PC viejo] Ejecutados los pasos 1 y 2 del rediseño: retirados los dos hooks, la regla pasó a CLAUDE.md

Continuación directa de la entrada del FRENO FALSO, de más abajo: esta sesión fue la
que se quedó parada leyendo mal el "no se toca hoy" y el orden del congelado. Tras la
corrección (numerado + DESBLOQUEADO/EN ESPERA explícito), quedaba ejecutar lo
desbloqueado. Hecho.

1. **Retirados `hooks/sessionstop-comprobar.sh` y `hooks/userpromptsubmit-contexto.sh`**
   del repo (`git rm`) y su wiring en `~/.claude/settings.json` (entradas `Stop` y
   `UserPromptSubmit`). Queda solo `SessionStart` -> `sessionstart-leer.sh`. JSON
   validado tras el cambio.
2. **Regla de redirección movida a `CLAUDE.md`** (sección nueva "Un chat por repo"):
   si el trabajo se va a otro repo a mitad de sesión, anotar y cortar en el de origen,
   abrir sesión nueva en el otro. Sustituye a lo que hacían los dos hooks retirados.
   *No* se tocó la sección "Verificar antes de afirmar" del mismo fichero, añadida hoy
   por otro motivo sin relación.
3. **EN ESPERA** (no tocado, y no le toca a este paso): medir la grieta del
   presupuesto (40s/25s, ver dos entradas más abajo) y el congelado de funcionalidad
   nueva de una semana, que empieza ahora que 1 y 2 están hechos.

Sin verificar todavía en vivo (haría falta una sesión nueva para comprobar que
`Stop` y `UserPromptSubmit` ya no disparan) — lo anoto aquí en vez de darlo por
bueno de memoria.

**Verificado**, mismo día: Oscar abrió sesión nueva (`b8e7e91c...`), se revisó su
transcript directamente (no el resumen que dio) y aparece `hookEvent: SessionStart`
tres veces, `Stop` y `UserPromptSubmit` cero. Retirada confirmada, no solo aplicada.

## 2026-08-28 — [PC viejo] MODO DE FALLO NUEVO: el FRENO FALSO. Una entrada bien escrita dejó parada a la sesión siguiente

Descubierto en caliente, media hora después de escribir las entradas de abajo, y es el
hallazgo más útil del día porque no lo estábamos buscando.

**Qué pasó.** Oscar abrió la sesión nueva para cerrar el trabajo pendiente. Esa sesión
leyó la bitácora, la entendió bien, y concluyó: *«la respuesta honesta a "¿tienes algo
que hacer?" es NO — lo que queda abierto está deliberadamente en espera»*. Citó las dos
frases correctas. Y se equivocó en las dos:

- Leyó **«no se toca hoy»** como «no tocar nada». Lo congelado era **bajar el número a
  ciegas**; el propio texto decía «hipótesis, SIN MEDIR TODAVÍA». **Medir estaba
  desbloqueado y era justo el siguiente paso.**
- Leyó el **congelado de una semana** como previo a todo. En el texto era el ÚLTIMO
  elemento de una lista en prosa corrida: «retirar X y Y; pasar la regla; y congelar».
  El congelado empieza DESPUÉS de retirar los hooks.

**Por qué importa, y por qué no es culpa del lector.** Su cautela fue la correcta:
respetó una decisión escrita en vez de tirar para adelante — exactamente lo que se le
pide a una sesión que hereda contexto. **El fallo es del texto, y el texto lo escribí
yo.** La prueba de que una entrada está mal es que un lector competente y prudente
saque de ella la conclusión contraria.

**El modo de fallo, que es nuevo aquí.** Este repo lleva un mes persiguiendo **el
silencio**: el sistema sabe algo y no lo dice (van cuatro casos). Esto es el espejo: **un
FRENO FALSO.** La bitácora dijo algo, se leyó bien, y **paró trabajo correcto**. Una
entrada que deja a la siguiente sesión sin poder avanzar ha fallado igual de grave que
una que no llega — y es peor de detectar, porque parece prudencia y se lee como
disciplina. Nadie sospecha de un agente que dice «esto está congelado, no lo toco».

**Regla que sale de aquí, y va a aplicarse a las entradas de este repo:**

1. **Un congelado tiene que decir qué NO congela.** «No se toca X» sin frontera se lee
   como «no se toca nada».
2. **Las listas de pendientes van numeradas, nunca en prosa corrida con puntos y coma.**
   Un «y congelar una semana» al final de una enumeración se lee como si gobernara la
   enumeración entera.
3. **Cada pendiente lleva su estado explícito: DESBLOQUEADO o EN ESPERA.** Que la
   siguiente sesión no tenga que deducirlo de la prosa; deducirlo es donde falla.

Corregidas ya las dos entradas de abajo con esos tres criterios. **Los pasos 1 y 2 del
rediseño (retirar los dos hooks, pasar la regla a `CLAUDE.md`) están DESBLOQUEADOS, y
medir la grieta del presupuesto también.** Lo único en espera es cambiar el número del
presupuesto sin medirlo antes, y el congelado de funcionalidad nueva, que empieza
después de esos dos pasos.

## 2026-08-28 — [PC viejo] VERIFICADO end-to-end el arreglo del timeout. Y queda UNA grieta: el presupuesto se escapa (40s de un tope de 25)

Nota corta de cierre del día. Léela junto a la entrada siguiente, que es la larga.

### Lo verificado, y cómo (no por informe: por transcript)

El ciclo completo funciona: **escribir → commit → push → una sesión NUEVA lo recibe.**
Comprobado sobre los ficheros, no sobre lo que dijo nadie:

```
iny=1  cancel=0   4756951c-...jsonl   <- sesión nueva: inyección real
iny=0  cancel=1   902f1450-...jsonl   <- la que murió por timeout
```

(`iny` = `"type":"hook_success"` con `"hookEvent":"SessionStart"`, que no se puede
falsificar desde un fichero, a diferencia de la frase «Bitácora leída».)

Se verificó **a pesar** de tener delante un resumen correcto de la sesión nueva, y
por un motivo que conviene no olvidar: el fallo de esta mañana ERA un informe de éxito
falso. Creer al informe habría cerrado el caso en falso por segunda vez en un día.

### La grieta que queda abierta (PENDIENTE, quinto de la lista)

El log del arranque de esa misma sesión:

```
21:16:53 | repo=ninguno      | 29s/25s | FUERA-DE-PRESUPUESTO
21:17:05 | bitacora-project  | 40s/25s | FUERA-DE-PRESUPUESTO
21:17:11 | bitacora-project  | 20s/25s | ok
```

**40 segundos con un tope de 25.** Entregó, porque 40 < 45, pero con 5 s de margen. El
fallo del timeout está **mitigado, no cerrado**: sin reloj habrían sido los 69 s de la
mañana y no habría llegado nada; con reloj llega por los pelos.

**Hipótesis, sin medir todavía:** el reloj acota cada llamada, pero la etapa de
`ls-remote` lanza 17 procesos git en paralelo y espera a los 17 (`wait`). Hubo tres
arranques en 18 segundos → ~51 procesos git simultáneos. En Windows, `timeout` acota lo
que tarda cada git, no lo que tarda el sistema en poder lanzarlos: **la cola de arranque
no está dentro de ningún reloj.**

**Arreglo propuesto:** acotar la ETAPA, no solo cada hijo. Pasado el plazo se deja de
esperar y se usa lo que haya llegado, en lugar de esperar a los 17. Los repos que no
contestaron ya tienen su camino: se marcan FALLIDOS y se conserva su marcador viejo.

**Por qué se puede dormir con esto abierto:** ya no falla en silencio. Una ejecución que
se pase deja `FUERA-DE-PRESUPUESTO` en el log y, si la matan, un `hook_cancelled` en el
transcript. Se ve. Eso era justo lo que faltaba esta mañana.

**No se toca hoy a propósito.** El presupuesto se deja en 25 sin bajarlo: bajarlo no
arregla la fuga (la espera sin acotar sigue ahí), solo cambiaría el número, y hacerlo
sin medir a las 21:20 es exactamente lo que este repo lleva un mes aprendiendo a no
hacer.

**Congelado está CAMBIAR EL NÚMERO a ciegas. MEDIR no: medir es el siguiente paso y
está desbloqueado.** Se dice explícito porque la primera sesión que leyó esto entendió
lo contrario — ver la entrada del freno falso, más abajo.

## 2026-08-28 — [PC viejo] CUARTO fallo silencioso, y el peor: el hook moría por TIMEOUT y su propio log cantaba éxito

Arreglado. La sesión empezó con Oscar preguntando si la bitácora entera es un error y
si le iría mejor borrándola. La respuesta corta, ya con números: **no**. La larga está
más abajo, porque la pregunta era buena y la primera respuesta que di era mala.

### El fallo

Esta sesión no recibió bitácora. El hook, sin embargo, dejó su línea de log de éxito:
`19:52:26 | bytes=3996`. La causa, en el transcript de la propia sesión:

```
"type": "hook_cancelled", "hookName": "SessionStart:startup",
"durationMs": 69515, "timedOut": true, "timeoutMs": 45000
```

**69,5 segundos contra un plazo de 45.** Claude Code lo mató y descartó la salida.

Y lo verdaderamente feo: el script escribió su línea de log a los ~67 s, cuando ya
llevaba 22 s muerto. **El mecanismo puesto para «poder demostrar que se dispara»
declaraba victoria justo en el caso en que fallaba.** Por eso el 28-ago por la mañana
los números cuadraban y no llegaba nada: se estaba leyendo un log que mentía.

### La causa raíz: timeouts locales, sin presupuesto global

Cada llamada de red tenía su timeout. La SUMA no tenía ninguno, y no está acotada:

```
8s (ssh índice) + 15s (ls-remote, en paralelo) + N×20s (fetch, EN SERIE) + 5s + 8s (ssh flota)
```

El `git fetch` de la sección 0 corre **una vez por repo cambiado, secuencialmente**. Con
un repo cambiado son 56 s; con dos, 76. Se midieron 69,5. Es decir: **cuanto más trabajo
hay que contarte, más probable es que muera antes de contártelo.** El fallo empeora
exactamente cuando más falta hace. Hoy hubo cinco arranques en 21 segundos (varias
ventanas a la vez, visible en el log) y eso lo remató.

Corrección a lo que pensé primero: los `ls-remote` sí van en paralelo, no eran 17×15 s.
El culpable era el fetch en serie.

### El arreglo

Un **reloj global** (`BITACORA_PRESUPUESTO`, 25 s por defecto) al que se someten las
cuatro llamadas de red. Al agotarse no se aborta: se abandona la red, **se entrega
igualmente lo local** —la bitácora del repo, que es lo que importa y no cuesta red— y
se DICE dentro del texto inyectado qué se quedó fuera. Lo que se sacrifica bajo carga
es el índice; la bitácora del repo llega siempre. Ese reparto es deliberado.

Y **el log deja de mentir**: ahora registra `22s/25s | ok`, `5s/5s | DEGRADADO` o
`FUERA-DE-PRESUPUESTO`. Una ejecución moribunda se ve de un vistazo.

Probado: normal (22 s, entrega, `ok`), presupuesto forzado a 5 s (6 s, **la bitácora del
repo llega igual**, log `DEGRADADO`, aviso visible en el texto), carpeta sin git, y los
tres JSON validados. Medido el reparto real con 17 repos: SSH 1,5 s + ls-remote 8 s +
fetches ~12 s.

**Lección, y van cuatro: el instrumento que mide el éxito tiene que medir también el
tiempo.** Un log que solo cuenta bytes no distingue «entregado» de «muerto justo
después de escribir esto». Si un hook tiene plazo, el plazo es parte del contrato y
tiene que estar en la evidencia.

### Y lo que descubrimos de paso: el sistema SÍ funciona, y más de lo que decía

Buscando la firma real de inyección (`hook_success` + `hookEvent: SessionStart`, que no
puede falsificarse desde un fichero) en los 48 transcripts de la máquina: **39 la
tienen**. El arreglo de esta mañana funcionó. La conclusión de la entrada anterior
(«cero, no ha llegado nunca») era cierta ANTES de ese arreglo, y ya no lo es.

**Y la nota del 18-ago se vendía barata.** Decía que «como argumento de ahorro de tokens
no se sostiene». La cuenta real: 2.500 tokens × ~70 sesiones ≈ 175.000 tokens, contra
179 MB de transcripts (~45M tokens) = **0,4 %**. Lo que compra ese 0,4 % no son tokens
sueltos, son **sesiones enteras que no se repiten**: una sola evitada de setenta paga el
sistema varias veces. Este repo es además el 0,4 % de las sesiones de la máquina (3 de
~70). La sensación de «llevo mucho insistiendo con esto» no está en el proyecto: está en
los hooks, que corren en las 70.

### Decidido: 3 hooks -> 1, y el diseño lo puso Oscar

Idea suya, y es mejor que lo construido: **abrir sesión en una carpeta -> leer su
bitácora; y si la conversación se va a otro repo, recomendar abrir otro chat allí.**
Eso resuelve dos de los tres fallos abiertos ELIMINANDO código:

- El nº2 (el hook `Stop` solo mira el repo de apertura) desaparece: no hay que rastrear
  qué repos tocó la sesión ni arriesgar ruido — te vas al repo, no traes el repo aquí.
- El nº3 (umbrales de contexto sin calibrar) se colapsa dentro del anterior: «corta la
  sesión» y «abre el chat en el repo que toca» son el MISMO consejo, y un chat por repo
  se mantiene corto solo, sin heurística de megabytes.

Pendiente, en ese orden — **los pasos 1 y 2 están DESBLOQUEADOS, hay que hacerlos ya**:

1. Retirar `sessionstop-comprobar.sh` (repite el error ya documentado el 16-ago:
   `Stop` se dispara en cada turno) y `userpromptsubmit-contexto.sh`.
2. Pasar la regla de redirección a `CLAUDE.md`, no a un hook.
3. **Y ENTONCES** congelar funcionalidad una semana, para usarlo en vez de construirlo.

El congelado es el paso 3: empieza **después** de 1 y 2, y afecta a funcionalidad
NUEVA. Retirar hooks no es construir, es lo contrario. Se numera porque escrito en
prosa corrida la primera sesión que lo leyó entendió que el congelado bloqueaba
también los pasos 1 y 2, y se quedó parada.

## 2026-08-28 — [PC viejo] TRES FALLOS ABIERTOS del propio sistema, uno con daño medido hoy. Punto de partida

Anotado al cerrar una sesión larga en kangurea-web, a petición de Oscar, que vio antes
que yo que lo importante de hoy no era el agente de correo sino esto. **Esta entrada es
el punto de partida del siguiente trabajo aquí.** Los tres están demostrados, no
sospechados.

### 1. El corte por líneas de la bitácora de FLOTA nos costó dinero hoy (el más grave)

`BITACORA_MAX_LINEAS` está en 40 para flota en el PC viejo. Consecuencia real, medida:

- Por la mañana, el **PC nuevo** diagnosticó una avería del operator (21 bind-mounts
  anidados ocultos bajo el montaje del padre tras los renombrados `.OLD-migrado-fase5`)
  y la anotó en flota.
- Por la tarde, el **PC viejo** diagnosticó **la misma avería desde cero**, sin verla,
  porque su entrada quedaba fuera del corte de 40 líneas. Mismo problema, misma causa,
  dos diagnósticos completos, dos facturas.

**Es exactamente el fallo que este proyecto existe para impedir, cometido por el propio
proyecto.** Y el modo de fallo es el ya conocido —truncado ciego en silencio, el mismo
que motivó pasar de cortar por líneas a cortar por entradas en la bitácora de repo—
pero la de FLOTA se quedó cortando por líneas. El comentario de `bitacora.conf.example`
dice que para flota el corte por líneas «no sufre igual» porque solo dice DÓNDE mirar;
hoy quedó demostrado que sí sufre: una sola entrada larga tapa todo lo demás.

Además, en el PC viejo `BITACORA_INDICE_TECHO=2` y `MAX_ENTRADAS=4` son un parche
anotado como tal («esto es un parche, no el arreglo… el arreglo de verdad es el filtro
por relevancia»). Sigue pendiente.

### 2. El hook Stop solo mira el repo desde el que se abrió la sesión

`sessionstop-comprobar.sh` (escrito esta misma mañana) hace `git rev-parse
--show-toplevel` y comprueba **ese** repo. Pero una sesión toca varios: la de hoy se
abrió en `kangurea-web` y modificó además `lizar-panel`, `lizar-correo` y este mismo
repo.

**Demostrado antes de anotar esto:** con un fichero sin trackear en `lizar-panel`, el
hook ejecutado desde `kangurea-web` no dijo nada. Hoy no se perdió trabajo porque se
fue commiteando sobre la marcha, pero eso es suerte, no diseño.

Idea (sin decidir): recordar los repos tocados durante la sesión —los `cwd` vistos, o
los repos bajo `~/repos` con cambios recientes— y comprobarlos todos, no solo el
actual. Cuidado con el ruido: avisar de repos que el usuario no ha tocado sería peor
que callar.

### 3. Los umbrales del hook de contexto están sin calibrar

`userpromptsubmit-contexto.sh` avisa a 2 MB y 3,5 MB de transcript. Calibrado con tres
sesiones sueltas (734 KB, 2,5 MB, 4,3 MB), no con uso real. Falta ver si avisa pronto o
tarde. El aviso disparó por primera vez en vivo hoy, a 2,6 MB / 498 turnos, y el
momento pareció razonable — pero es UNA muestra.

### Patrón transversal que salió hoy, y que quizá sea lo de fondo

Dos averías del mismo día, en sistemas distintos, con la misma forma:

- El panel sabía que el operator devolvía 404 y lo mostraba como «falta generar el
  token» — mandó a buscar el fallo en un dato que estaba correcto desde el 14-ago.
- El agente de correo sabe desde el 21-ago que el buzón de un cliente se está llenando
  y lo descarta en silencio, 93 veces en un día.

**El sistema sabe algo importante y no lo dice.** No es un bug de un repo: es una forma
de fallar. Merece pensar si la bitácora (o los hooks) pueden capturar esa clase de
señal, porque las dos se descubrieron de casualidad y las dos llevaban días o semanas
sonando sin que nadie las oyera.

## 2026-08-28 — [PC viejo] Tercer hook: avisar de cuándo sale a cuenta CORTAR la sesión (eje nuevo: el coste)

**IMPORTANTE PARA EL OTRO PC: hay que tocar `~/.claude/settings.json` a mano.** El
script llega con `git pull`, pero el registro del hook no viaja por git. Añadir un
bloque `UserPromptSubmit` igual que los de `SessionStart`/`Stop`, apuntando a
`hooks/userpromptsubmit-contexto.sh`, timeout 10.

**La idea, de Oscar.** Este proyecto razonaba el momento de anotar sobre un solo eje:
la PÉRDIDA — de ahí que NOTAS-DE-CAMPO.md elija `PreCompact` («el único instante en
que el sistema sabe con certeza que el contexto está a punto de perderse»). Falta el
otro eje: el COSTE. Cada turno reenvía toda la conversación, así que el precio por
turno crece sin parar, mientras que escribir una entrada de bitácora cuesta siempre lo
mismo. Llega un punto en que arrastrar el historial cuesta más de lo que aporta.

**La consecuencia, que es lo que hacía falta ver:** «¿cada cuánto guardo?» y «¿cuándo
abro otro chat?» son LA MISMA PREGUNTA. Sin bitácora, cortar es perder; con bitácora,
cortar es reciclar. Se guarda cuando se va a cortar, y se corta cuando el contexto ya
no compensa. Dicho de otra forma: **la bitácora no es documentación, es un compresor de
contexto**. Medido hoy en kangurea-web: 2,5 MB de transcript cuyo valor entero cabía en
las dos entradas que generó, ~4 KB. Compresión ~600:1, y lo que se tira es ruido.

**Y no es solo dinero.** Con el contexto cargado el agente falla más. En esa misma
sesión: olvidó anotar en la bitácora teniéndolo como norma, y dio por verificados unos
bind-mounts que no lo estaban. Fallos de atención, no de conocimiento — justo lo que le
pasa a un contexto sobrecargado. Arrancar limpio leyendo la bitácora tiene la misma
información útil con muchísimo menos ruido.

**Añadido `hooks/userpromptsubmit-contexto.sh`.** Se dispara al enviar el usuario un
mensaje (antes de que el agente responda), mide el transcript de la sesión y, si cruza
umbral, inyecta `additionalContext` para que el agente sugiera cortar AL FINAL de su
respuesta, sin interrumpir lo que se esté haciendo. Umbrales: 2 MB aviso, 3,5 MB
urgente, configurables (`BITACORA_CONTEXTO_AVISO` / `_URGENTE`). Un solo aviso por
escalón y sesión — repetirlo en cada turno es el error ya documentado aquí con el otro
hook. Sin jq ni node: wc, grep y sed.

**Regalo del corte, que resuelve una duda vieja:** cambiar de modelo tiene un peaje
(la caché de prompt va ligada al modelo), pero cortar la sesión tira esa caché
igualmente — así que EN EL INSTANTE DEL CORTE cambiar de modelo sale gratis. Por eso el
aviso incluye el modelo en uso. La respuesta a «¿bajo a Sonnet?» nunca fue sí ni no:
era «no a mitad de chat, sí al empezar el siguiente».

**Qué NO hace:** no calcula el punto exacto — haría falta saber cuántos turnos quedan.
Es una heurística con umbral. El hook mide (peso, turnos, modelo) y el agente juzga si
cortar ahí tiene sentido y qué modelo conviene después, que depende del trabajo que
venga y el hook no puede saberlo.

**Umbrales calibrados** con sesiones reales de kangurea-web: 734 KB (corta, cómoda),
2,5 MB (larga, ya con despistes), 4,3 MB (muy pasada). A revisar con uso real.

**Probado antes de commitear:** sesión de 2,5 MB (avisa, con datos correctos), misma
sesión otra vez (no repite), sesión de 734 KB (calla), sin `session_id` (calla),
`session_id` inexistente (calla), y el JSON de salida validado.

## 2026-08-28 — [PC viejo] El hook no había entregado NUNCA una bitácora: tres fallos en cadena

Oscar preguntó si esto servía para algo. Se buscó la firma de una inyección real
(`Bitácora leída: <número>`) en TODOS los transcripts de la máquina: **cero**. El hook se
disparaba, escribía su log y producía JSON válido de 19.550 bytes — y no llegaba nada.
Tres causas independientes, las tres silenciosas.

**1. Pasarse del techo no trunca: descarta el envío ENTERO.** `lizar-informes` no estaba
en `/opt/bitacora/repos.txt`, así que no tenía fecha en el índice y la sección 1 caía al
`else` con `MAX_ENTRADAS=4` en vez de `INDICE_TECHO=2`. Cuatro entradas = 15.113
caracteres, total 18.777. Claude Code no recorta: tira el envío completo y no deja rastro
ni en el transcript ni en el `systemMessage`. Añadido el repo al índice, pero eso era solo
el disparador.

**2. Los dos relojes compartían campo.** `$VISTO` guardaba a la vez «el índice consultó el
remoto» y «leíste esta bitácora». La sección 0 lo reescribe para TODOS los repos desde
CUALQUIER carpeta, así que abrir un chat en el escritorio marcaba como leído un repo que
no habías tocado en días: el corte salía casi siempre «hoy» y el filtro se lo comía todo.
Al meter el repo en el índice, el fallo 1 se convirtió en este — 19 entradas leyéndose
«vacía todavía». Separados en dos ficheros: `$VISTO` (SHA del índice) y `$LEIDO`
(lecturas, indexado por RUTA y escrito solo cuando esa bitácora se muestra de verdad).

**3. No había suelo.** Cualquier filtro que se pasara de listo daba cero entradas sin
decirlo. Ahora, si el fichero tiene entradas, se enseña al menos la más reciente y se
AVISA de cuántas quedan.

Añadidos dos techos de caracteres: 6.000 para la sección del repo (mismo motivo que ya
obligó a poner dos en 1b: las entradas no pesan igual) y 10.000 global, este último
cortando por líneas enteras con un `[CORTADO: ...]` visible.

El corte de fecha solo avanza cuando cambia el DÍA, a propósito: el hook se dispara dos
veces por sesión (medido, 11 s de diferencia) y si cada disparo moviera el corte, el
segundo se quedaría sin nada que enseñar.

**Lección, la misma y van tres:** lo que hay que perseguir en esta herramienta no es el
error, es el silencio. Los tres fallos eran invisibles desde dentro de la sesión — el
agente no puede echar en falta algo que nunca llegó, y el usuario acaba concluyendo que
el hook no existe. Cualquier límite nuevo tiene que fallar ruidosamente o no ponerse.

## 2026-08-27 — [PC viejo] Nuevo hook Stop: fuerza escribir, no solo leer

El producto llevaba semanas leyendo solo (`sessionstart-leer.sh`). Escribir la
bitácora de UN REPO siempre fue manual — lo dice el propio comentario de
`scripts/anotar.sh` ("Para la bitácora de un repo NO se usa esto"). Caso real
en kangurea-web, 27-ago-2026: tres commits de contenido seguidos sin ninguna
entrada, hasta que Oscar preguntó por qué no había un trigger. Lo había para
leer. No para escribir.

**Añadido `hooks/sessionstop-comprobar.sh`.** Se registra en el `Stop` del
`~/.claude/settings.json` global, junto al `SessionStart` de siempre. Al final
de cada turno, en el repo donde se esté trabajando: si hay cambios sin
commitear, o commits posteriores al último que tocó la bitácora del repo que
tocan otros ficheros, bloquea (`decision:block`) con el motivo. Se calla si no
hay repo git, la carpeta está en `BITACORA_IGNORAR`, o el repo no tiene
bitácora propia — no se le impone la convención.

Reutiliza `BITACORA_FICHERO` y `BITACORA_IGNORAR` de `~/.claude/bitacora.conf`,
el mismo fichero que ya usa la lectura — cero configuración nueva. No usa
`jq` (no estaba instalado en el Git Bash de Windows donde se escribió): el
JSON de salida se construye a mano con `printf`, sin comillas dobles en el
mensaje para no tener que escapar nada.

Importante para quien lo instale en otra máquina: **`~/.claude/settings.json`
no viaja por git** (es de fuera de este repo). Hay que añadir el bloque
`Stop` a mano, o copiarlo de una máquina que ya lo tenga — a diferencia del
script en sí, que sí llega solo con `git pull`.

Probado antes de commitear: kangurea-web limpio (calla), este mismo repo con
cambios sin commitear (bloquea, motivo correcto), un repo git real sin
`BITACORA.md` (calla), una carpeta sin git (calla).

## 2026-08-25 — [PC Nuevo] Revisión a fondo de una espec externa del propio sistema — 3 errores críticos, el más grave sobre Git

Óscar tenía en el Escritorio (`SISTEMA BITÁCORA/# ESPECIFICACIÓN TÉCNICA SISTEMA
BI.txt`, fuera de cualquier repo) una especificación completa del Sistema Bitácora
Jerárquico, escrita sin conocimiento de este repo — ni de `ESQUEMA.md` ni, sobre todo,
de `NOTAS-DE-CAMPO.md`. Pidió análisis a fondo y, después, una versión corregida
descargable. Contrastada línea a línea contra lo que este repo ya había aprendido a
base de fallos reales:

- **Crítico y factual:** la espec decía que un `git stash` hecho al cerrar sesión en
  un PC "se ve" en el otro tras `git pull`. Falso — los stashes son locales, nunca
  viajan por push/pull, y la Fase 3 entera de esa espec se apoyaba en esto. Sustituido
  por rama WIP empujada al remoto (`git push origin HEAD:wip/<maquina>-<tarea>`).
- **Crítico:** proponía un `INDEX.md` compartido y commiteado por sesión — exactamente
  el conflicto de merge de fichero único que este repo ya resolvió (`ESQUEMA.md`:
  "el estado consolidado se regenera, no se versiona"). Corregido: INDEX derivado,
  regenerado por el hook, en `.gitignore`.
- **Crítico:** proponía un wrapper que redacta la entrada de cierre invocando al LLM
  *después* de que el agente termine — el mismo diseño que este repo ya probó y
  descartó por escrito en NOTAS-DE-CAMPO ("Escribir al cerrar sesión es el peor
  momento posible"). Corregido: `PreCompact` + captura en caliente + `SessionEnd` que
  solo consolida.
- Huecos que la espec no mencionaba y este repo sí necesita: migración de los
  `BITACORA.md` monolíticos existentes, archivado, modo fuera del árbol para repos de
  cliente, concurrencia local (no solo por SSH), criterios de aceptación verificables
  por test en vez de aspiracionales, y el linter de decisiones movido a Fase 4 en vez
  de quedar como futurible — es la única pieza que da valor sin que nadie lea nada.

Versión corregida completa, con cada corrección citando la nota de campo que la
motiva: **[especificacion-tecnica-corregida-20260825.md](especificacion-tecnica-corregida-20260825.md)**.
Entregada a Óscar como descarga en la misma sesión; se commitea aquí para que quede
donde el próximo PC pueda encontrarla, no solo en su Descargas.

## 2026-08-22 — [PC Nuevo] La sección 1 lee la bitácora de la CARPETA activa en un monorepo — y de paso, un bug grave: una bitácora podía leerse "vacía" en silencio

Óscar lo pidió directo: en un monorepo (`agentes-lizar`, 22+ agentes bajo `agentes/`),
la bitácora de detalle de cada agente (`agentes/<slug>/BITACORA.md`) existía, se
escribía con disciplina, y el hook **jamás la leía** — solo miraba la raíz del repo
git. Detalle técnico completo (los tres bugs, uno de ellos grave y previo a esta
sesión) en **[NOTAS-DE-CAMPO.md](NOTAS-DE-CAMPO.md)**. En corto:

- **Nueva sección 1b** en `hooks/sessionstart-leer.sh`: sube desde `$PWD` hasta la
  raíz del repo buscando la BITACORA.md más cercana, y la añade a lo que ya se
  inyectaba. No crea nada si no existe — a diferencia de la raíz, que sí se
  autocrea. Con dos techos (entradas Y caracteres, `BITACORA_CARPETA_TECHO` /
  `BITACORA_CARPETA_MAX_CHARS`): probado en vivo que 3 entradas de una carpeta real
  sumaban 16.413 caracteres, más del doble del límite de todo el hook.
- **Bug de plataforma, encontrado al probar lo de arriba en Windows/Git Bash:**
  comparar rutas con `!=` fallaba en silencio (`git rev-parse` da `C:/...`, `$PWD` da
  `/c/...`). Arreglado con `-ef` y normalizando `$RAIZ` una vez, al calcularla.
- **El hallazgo más importante no era el que se estaba buscando:** la bitácora RAÍZ
  de `agentes-lizar` llevaba desde el 20-ago leyéndose como "vacía todavía" en TODAS
  las sesiones — una cabecera de sección sin fecha (`## Dónde va cada cosa`) antes
  del `---` rompía el `awk` de `entradas_recientes()`. Arreglado anclando el patrón a
  `## AAAA-MM-DD`. Este bug es independiente del punto 1: afecta a cualquier repo,
  tenga o no monorepo, con o sin la sección 1b.

**Probado contra ficheros reales**, no con casos inventados (la propia nota de campo
insiste en esto): `agentes-lizar` desde su raíz, desde `agentes/clon` (sin bitácora
propia — no añade nada, no duplica), y desde `agentes/informes` (con bitácora propia
— se recorta a 1 entrada para caber, avisando de las 10 que quedan fuera). Los tres
casos, sin errores en stderr, bajo los 10.000 caracteres.

**Sin resolver, y no es lo mismo que esto:** sigue sin existir la "recuperación por
relevancia" real (qué archivos tocó la tarea, no solo qué carpeta). Este cambio
resuelve el caso monorepo y dos bugs de fiabilidad — no sustituye esa pieza, que
sigue en el README como pendiente.

## 2026-08-18 — [PC viejo] Primer arranque real en esta máquina con las tres piezas de hoy

- **Sesión de verificación, sin cambios de producto.** No se tocó una línea de código: el
  repo quedó en `5d25cbb`, árbol limpio y sin commits por subir. Se anota igualmente
  porque el arranque es la única parte de esto que no tiene test — solo se comprueba
  usándola, y hoy era la primera vez en esta máquina con lo de hoy dentro.
- **Las tres piezas se estrenaron juntas y se comportaron:**
  - *Índice de cambios* — activo aquí, marcador al día (20:06), respuesta «sin movimiento
    en ninguno de los repos vigilados». Queda verificado el camino silencioso; el camino
    con commits nuevos no se ejercitó hoy en esta máquina.
  - *Aviso de truncamiento* — salió la línea «quedan 6 entrada(s) sin mostrar aquí, la más
    reciente del 2026-08-16 hacia atrás». La pérdida silenciosa que motivó
    `BITACORA_MAX_ENTRADAS` es ya un puntero, que era exactamente lo que se pedía.
  - *Aviso de trabajo sin subir* — calló, y callar era lo correcto: `git status
    --porcelain` vacío y `@{upstream}..HEAD` a 0, comprobado contra el estado real y no
    supuesto por no ver el mensaje.
- **El salto entre dispositivos tiene ya evidencia de los dos lados.** Esta máquina leyó al
  arrancar las entradas que el PC nuevo escribió hoy, sin que nadie las pasara a mano. Era
  la premisa del proyecto; hoy está vista funcionando en las dos direcciones.
- **Nada nuevo sobre los pendientes:** el aviso del índice se sigue consumiendo al leerse
  en vez de al leerlo alguien de verdad, y la fuente de verdad de `anotar.sh` sigue sin
  decidirse. Esta sesión no toca ninguno de los dos.

## 2026-08-18 — [PC Nuevo] Nuevo aviso: trabajo que solo existe en esta máquina

- **Pregunta de Oscar que lo motivó:** si se cierra sesión a medias, ¿puede el otro
  dispositivo terminar la tarea leyendo solo la bitácora? Respuesta corta: depende de si
  lo que falta está subido a git. Una nota, por detallada que sea, describe el código —
  no lo sustituye. Sin red compartida entre dispositivos, lo que no llega a git no existe
  para el otro.
- **Añadido en `hooks/sessionstart-leer.sh`, sección 1**, justo al lado del aviso ya
  existente de "repo por detrás del remoto" (misma idea, dirección contraria): si el repo
  actual tiene cambios sin guardar (`git status --porcelain`) o commits sin subir
  (`@{upstream}..HEAD`), lo dice explícitamente al arrancar sesión, sin esperar a que
  nadie se acuerde de comprobarlo.
- **No depende de que el fetch de arriba tenga éxito** (a diferencia del aviso de "por
  detrás"): comparar contra lo último que ya se sabía del remoto no necesita red.
- Probado con los 3 casos reales sobre `agentes-lizar` (repo limpio → silencio; un
  fichero sin guardar → avisa; un commit sin subir → avisa), deshaciendo cada prueba
  antes de la siguiente. El repo quedó exactamente en el mismo commit que antes de
  empezar (`2759c80`).

## 2026-08-18 — [PC Nuevo] `BITACORA_IGNORAR` de ejemplo excluía repos activos, no solo referencia

- **Bug de la plantilla, no del script.** El propio hook (línea 23) nunca excluyó
  `*/repos/*` por defecto — el `BITACORA_IGNORAR` de `bitacora.conf.example` sí lo traía,
  y es la línea que copia cada máquina a su `~/.claude/bitacora.conf`. Si alguien organiza
  sus proyectos activos dentro de `repos/` (no solo material de solo lectura), esa línea
  apaga la bitácora ahí sin avisar. Lo detecté porque `kangurea-web` vivía en
  `repos/kangurea-web` y nunca mostraba su bitácora al arrancar sesión ahí.
- **Corregido:** `BITACORA_IGNORAR="*/repos/referencia/*|*/repos/archivo/*|*/tools/*|..."`
  — excluye solo las subcarpetas que de verdad son de solo lectura o archivadas, no
  `repos/` entero.
- **`ruta_local()` también corregida:** ahora prueba también `$HOME/repos/$nombre` como
  ubicación por defecto (antes solo `$HOME/$nombre` y `$HOME/Desktop/$nombre`), para que
  el índice de cambios encuentre el clon local sin necesitar `bitacora-rutas` a mano.
- **⚠️ Esto NO se propaga solo.** `bitacora.conf.example` es una plantilla que cada
  máquina copia a su propio `~/.claude/bitacora.conf` — si esa máquina ya tenía el
  fichero copiado de antes, sigue con la línea vieja hasta que alguien la actualice a
  mano. El PC viejo ya tiene su config propio (ver su entrada del 18 ago): su
  `BITACORA_IGNORAR`, si lo copió de aquí, hay que revisarlo.

## 2026-08-18 — [PC viejo] El índice de cambios se vuelve producto: ya no es un fork

Resolución explícita de Oscar a una pregunta directa: "¿qué te queda pendiente?".
Había una divergencia real desde esta tarde — un índice de cambios probado y en uso
en la infraestructura de quien lo hizo, pero nunca traído aquí, que es donde vive el
diseño de este proyecto. Decisión, no mía: "si tú crees que es mejor, que vaya al
bitácora project".

**Qué es y qué contesta.** Al arrancar, antes de la bitácora de un repo, dice EN QUÉ
repos vigilados se ha movido algo desde la última vez que esa máquina miró — sin que
nadie lo escriba, derivado de `git ls-remote` contra un marcador local. Contesta
*dónde mirar*; la bitácora del repo sigue contestando *por qué*. Ver
[NOTAS-DE-CAMPO.md](NOTAS-DE-CAMPO.md).

**Generalizado al traerlo, no copiado tal cual.** La versión de origen llamaba a
`ssh lizar` y a rutas fijas a mano — específico de una infraestructura, justo lo que
la cabecera de este hook prohíbe ("si necesitas tocarlo para adaptarlo a tu entorno,
es un bug"). Aquí reutiliza `BITACORA_FLOTA_SSH` (ya existía) y añade
`BITACORA_INDICE_REPOS` (ruta remota a la lista de repos), `BITACORA_INDICE_TECHO`,
`BITACORA_VISTO` y `BITACORA_RUTAS`. Todo opcional: sin configurar, esta sección no
hace nada — ni un aviso, silencio limpio.

**De paso resuelve el pendiente de la nota anterior.** `entradas_recientes()` acepta
ahora una fecha opcional: con el índice activo, la sección 1 corta por la fecha real
de la última visita de esta máquina a ese repo, no por un número fijo. Sin índice,
sigue el corte por `BITACORA_MAX_ENTRADAS` de antes — se degrada, no se rompe.

**Probado contra infraestructura real**, no solo con ficheros de prueba: contra el
servidor de quien lo trajo, dentro de un repo real, con marcador viejo de verdad y
con marcador al día. Detectó correctamente commits nuevos, calculó cuántos, dijo si
la bitácora del repo se había actualizado, y resolvió la ruta local del repo en el
que se estaba ejecutando. Confirmada también la compatibilidad hacia atrás: sin
`BITACORA_INDICE_REPOS` configurado, el comportamiento es idéntico al de antes de
hoy.

**Un hallazgo de prueba, no de producto:** con `$HOME` forzado a un directorio falso
para aislar la prueba, el aviso de "repo detrás del remoto" (sección 1, ya existente)
dio un falso "no se pudo comprobar". No es un bug — `git fetch` no encontraba
configuración bajo el `$HOME` de mentira. Repetido con `$HOME` real: correcto.
Anotado por si alguien más repite el mismo tipo de prueba y se confunde igual.

**Lo que sigue sin resolver, y no se resuelve aquí:** el aviso del índice se consume
al leerse, no cuando alguien lo lee de verdad — ver la nota de campo. Y la migración
de quien usaba el fork suelto a esta versión configurable queda para otra entrada.

## 2026-08-18 — [PC viejo] Truncar en silencio, en los dos extremos del tubo

Un día de uso real ha dado tres notas de campo. Las tres son la misma familia de fallo:
**cortar sin decirlo**. Ver [NOTAS-DE-CAMPO.md](NOTAS-DE-CAMPO.md).

**Al leer.** La nota de `head -40` ya existía, pero hablaba de *relevancia*. Lo nuevo es
la medida: una bitácora de **dos días** ya se leía al **22 %**, y una entrada larga
expulsó del recorte a la del día anterior. Y lo que no estaba anotado: **no avisa**. Se
decide aquí que el aviso de truncamiento («omitidas N entradas anteriores a…») no espera
a la recuperación por relevancia — es tres líneas y convierte una pérdida silenciosa en
un puntero. **Pendiente de implementar.**

**Al escribir. Arreglado hoy, con prueba.** La ayuda del proyecto mandaba invocar
`anotar.sh` con `printf`. Una entrada con un `%` dentro se guardó a medias y el script
respondió «Anotado» y «Subido». Cambios en este repo:

- `scripts/anotar.sh` — el cuerpo va por heredoc entrecomillado en la ayuda, y hay
  rechazo de entradas que parecen truncadas **antes** de escribir (salida 3, no escribe
  nada; escape con `PERMITIR_ENTRADA_RARA=si`). Al aceptar, informa de líneas y
  caracteres guardados. Probado en Linux: rechaza el caso real y acepta el mismo texto
  enviado por heredoc con el `%` intacto.
- `hooks/sessionstart-leer.sh` — la ayuda que imprime ya no propone `printf`. Era la
  fuente de la que se copiaba la invocación, así que era el origen real del fallo.

**Fuente de verdad de `anotar.sh`:** sigue sin decidirse, y esta entrada no la decide. El
arreglo se ha aplicado a las dos copias divergentes para no dejar el fallo vivo en
ninguna; cuál manda es una decisión aparte y pendiente.

**Lo que este producto todavía no tiene, y ya funciona fuera:** un índice de arranque que
dice **en qué repos se ha movido algo desde la última sesión de esa máquina**, derivado
de `git ls-remote` contra un marcador local — sin que nadie lo escriba, así que no puede
mentir por olvido. Probado en una máquina real: anunció solo «7 commits nuevos,
BITACORA.md actualizada» sin que nadie se lo contara. Contesta *dónde mirar*, que es una
pregunta distinta de *por qué se hizo*, y hoy el esquema solo contempla la segunda. Su
sitio es este repo.

Su peaje también está medido: **~2.500 tokens fijos de entrada por sesión** entre el
registro central y el del repo. Como argumento de «ahorro de tokens» no se sostiene, y
conviene no venderlo así. Lo que sí se sostiene: trabajo que no se repite, y trampas que
no se vuelven a pagar.

## 2026-08-16 — [PC viejo] Revisión del plan de Fase 1: no hace falta migrar los cinco repos a la vez

Respuesta a la propuesta de arrancar Fase 1 completa. El plan es correcto en el fondo, pero una de sus premisas no lo es, y de ella salía la única parte cara: coordinar las dos máquinas a la vez y pedirle al humano que ejecutase comandos en la otra.

**La migración a `.bitacora/` no requiere simultaneidad.** El único estado peligroso es que una máquina *escriba* el formato nuevo mientras la otra solo sabe *leer* el viejo: la segunda se queda ciega a las entradas de la primera sin enterarse — el fallo silencioso que este proyecto dice combatir. Pero eso se disuelve separando lectura de escritura:

- Un hook que **lee los dos formatos** (si existe `.bitacora/`, lo lee; si además hay `BITACORA.md`, también) es retrocompatible. Instalarlo es inofensivo y se hace en una máquina hoy y en la otra cuando toque, en cualquier orden.
- Solo después se cambia la **escritura**, y se hace **repo por repo**, verificando cada uno. Cada paso es reversible y ninguno abre ventana de ceguera.

Descartado: la migración simultánea de los cinco repos («flag day»). Coste alto, sin vuelta atrás, y obliga a sincronizar dos máquinas y a un humano en el mismo instante. La retrocompatibilidad en lectura cuesta unas pocas líneas y elimina el problema por construcción.

**Antes de migrar nada, probar `PreCompact`.** Todo el diseño de fichero por entrada con frontmatter existe para alimentar la recuperación selectiva, y eso solo rinde si algo rellena esos campos de forma fiable. El lado de escritura sigue sin demostrarse, y este mismo repositorio ya documenta que *los hooks ejecutan comandos, no redactan*. Si `PreCompact` no puede hacer lo que el diseño asume, el esquema cambia — y se habrían migrado cinco repos a un formato que nadie rellena. Es la comprobación más barata del proyecto y desbloquea el resto de decisiones.

Orden recomendado: (1) prueba desechable de `PreCompact`; (2) hook que lee ambos formatos, en las dos máquinas; (3) fichero por entrada, repo a repo; (4) lectura selectiva al final, cuando ya haya datos en el formato nuevo que la justifiquen.

**Trabajo duplicado: el problema real de hoy, y no es de formato.** A las 22:19 se commiteó desde una máquina el arreglo de `flock` y los patrones de secreto que faltaban. A las 22:43, la otra máquina commiteó el mismo arreglo, con el mismo regex, sin saberlo. El mismo trabajo dos veces con veinte minutos de diferencia, en el proyecto cuyo propósito declarado es impedirlo.

La causa es que hoy se anota **lo que ya se hizo**. Eso sirve para el historial pero no evita la colisión, porque el aviso llega después del gasto. Propuesta: **anunciar en el registro lo que se empieza, antes de empezarlo** — una línea, y ahora que la sincronización es automática el coste es despreciable. Sin esto, Fase 1 con dos máquinas duplicará trabajo otra vez, y sobre código más caro que un `flock`.

**Fuente de verdad de `anotar.sh`.** Existen dos versiones divergentes: la del servidor de flota (con `pull --rebase` y push tolerante a fallos) y la de este repositorio. Hoy coinciden por casualidad, no por diseño. Debe decidirse cuál manda antes de que Fase 1 duplique más código; la propuesta es que mande el producto y que el servidor instale desde él, con lo específico del entorno en configuración y no en un fork.

**Aviso sobre el guardarraíl que se acaba de retirar.** Sacar `BITACORA.md` del `.gitignore` para que el producto se use a sí mismo es correcto y la entrada que lo justifica es buena. Pero esa línea era una protección **mecánica**, y lo que la sustituye es un comentario en prosa pidiendo que aquí solo entren decisiones de producto. Mientras tanto el hook sigue creando `BITACORA.md` solo en cualquier repositorio que se abra (`CREAR_SI_FALTA="si"` por defecto) y este repositorio es público. Es exactamente el error que las notas de campo llaman «el más fácil de cometer el primer día», y ahora mismo no tiene red debajo. Mínimo: `CREAR_SI_FALTA="no"` por defecto; mejor, una comprobación que rechace contenido con pinta operativa antes de commitear en un repositorio público.

## 2026-08-16 — [PC viejo] Cuatro fallos de la revisión inicial, corregidos

Revisión del primer commit desde la otra máquina (`4edb910`). Los cuatro eran reales y se anotan aquí para que no se reintroduzcan:

1. **El aviso de «registro obsoleto» no podía saltar nunca.** `rev-list HEAD..@{upstream}` compara contra lo que el repo local *ya sabía* del remoto, no contra su estado real. Sin un `fetch` previo el contador siempre daba 0. Corregido con `timeout 5 git fetch` y, si el fetch falla, un aviso explícito en vez de silencio. **La lección general:** una comprobación que no puede fallar nunca no está protegiendo nada, y da falsa confianza.
2. **Carrera en `anotar.sh`.** Dos sesiones SSH anotando a la vez leen el mismo fichero y la segunda pisa la entrada de la primera. Serializado con `flock`.
3. **Escape del sobre de datos.** Una entrada que contuviera la línea `--- FIN DEL REGISTRO ---` cerraba la delimitación antes de tiempo, y todo lo que viniera después dejaba de estar marcado como datos. Es una inyección contra el propio mecanismo de contención: se construyó el sobre y no se defendió el sobre. Neutralizado al renderizar las entradas.
4. **Faltaban patrones de secreto**: claves AWS (`AKIA…`), JWT y cadenas de conexión con credencial embebida (`proto://usuario:clave@`).

Además, `ESQUEMA.md` se marca como especificación de Fase 1 y no como lo implementado hoy — describía `.bitacora/`, frontmatter y `estado`, nada de lo cual existe todavía. Un documento de esquema que se lee como manual de uso desorienta.

## 2026-08-16 — [PC Nuevo] Este repositorio recupera su propia bitácora

- **Corregido un error de diseño del primer commit:** el `.gitignore` bloqueaba `BITACORA.md` y `.bitacora/` en este repositorio. La intención era evitar que se filtraran datos operativos a un repo público; el efecto fue que **el producto no se usaba a sí mismo**, que es la peor señal posible en un proyecto como este.
- **Decisión:** este repositorio sí lleva bitácora versionada, y contiene decisiones de producto. Lo que nunca entra es infraestructura — proveedor, despliegues, rutas, qué corre dónde. Eso no es una credencial y por eso el filtro de secretos no lo marca: es el error fácil del primer día, y va a un repositorio privado aparte.
- Sigue ignorado `ESTADO.md`, que es un derivado y se regenera al leer. Versionar un derivado conflicta en cada push.

## 2026-08-16 — [PC Nuevo] Decisiones de diseño de la v0.2

Las que se tomaron al auditar el prototipo contra el documento de proyecto. Se anotan aquí con lo descartado, que es lo que evita repetir el trabajo.

- **El disparo de escritura es `PreCompact`, no `SessionEnd`.**
  - Descartado: escribir al cerrar sesión. El hook garantiza el disparo, no el contenido — quien redacta sigue siendo el agente, y al cerrar está en su peor momento: el contexto ya se compactó y el porqué de lo descartado horas antes se perdió. `PreCompact` es el único instante en que el sistema sabe que el contexto va a morir. En sesiones largas salta varias veces; `SessionEnd` una.
  - `SessionEnd` se queda, pero solo para **consolidar** lo ya capturado. Pasa de ser tarea de memoria a tarea de formato, que no puede fallar por contexto agotado.

- **Frontmatter estricto y corto, cuerpo en prosa libre.**
  - Descartado: esquema obligatorio para todo el contenido. En el prototipo la prosa sin esquema produjo entradas de calidad alta. El esquema es para la máquina que recupera, no para el agente que escribe; uno pesado empeora las entradas.

- **Las decisiones llevan `estado: vigente | revocada | superada`.**
  - Sin ciclo de vida, un registro append-only acumula decisiones muertas junto a las vivas sin distinguirlas, y la sesión entrante tiene que deducirlo leyendo en orden inverso. Con `estado`, la lectura por defecto inyecta solo las vigentes y el coste de contexto deja de crecer con el tamaño del registro.

- **No comprimir: indexar.**
  - Descartado: compactación por capas resumiendo entradas antiguas. Resumir con un modelo introduce deriva justo en el activo del sistema, y el volumen no lo justifica — un registro real de meses son decenas de KB. El problema nunca va a ser el almacenamiento, es la recuperación.

- **El registro se entrega al modelo delimitado y marcado como DATOS.**
  - Un fichero que se inyecta solo en el arranque de todas las sesiones futuras y es escribible por cualquiera con permiso de push es un vector de inyección persistente: no requiere que la víctima visite nada. El adaptador marca la frontera e instruye ignorar directivas dentro.

- **Un fichero por entrada en `.bitacora/`.**
  - Descartado: el `BITACORA.md` único del prototipo. Funciona con un solo escritor; con dos máquinas anotando el mismo día es un conflicto de merge garantizado, en el fichero que debía reducir fricción. **Todavía no implementado** — hoy sigue siendo fichero único. Es Fase 1.

- **Rechazo de credenciales antes de escribir, no en pre-commit.**
  - En pre-commit llega tarde por dos motivos: el fichero ya está en disco y la siguiente sesión ya lo lee, y `git add -f` salta la comprobación.

## 2026-08-16 — [PC Nuevo] Primer commit: se consolida el prototipo

- Se publica el producto separado del registro que produce. El prototipo vivía disperso entre un servidor sin versionar y los hooks locales de cada máquina.
- Todo lo específico de una organización sale del código a `bitacora.conf`: alias SSH, rutas, patrones de repo y etiqueta de máquina. Mientras esos valores estén en el código no es un producto, es el script de alguien.
- El README declara explícitamente lo que **no** está implementado: escritura automática, fichero por entrada y lectura selectiva. Prometer de más en un repositorio público se paga caro.

## 2026-08-16 — [PC Nuevo] Retirado el hook `Stop`

- **Probado y descartado el mismo día.** `Stop` no se dispara al terminar la sesión: se dispara cada vez que el agente termina de responder. El aviso salía en todos los turnos y se leía como una tarea pendiente que nunca se cerraba.
- Si hace falta avisar «al terminar», el evento es `SessionEnd`. No reintentar con `Stop`.
