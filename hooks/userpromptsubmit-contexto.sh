#!/bin/bash
# Bitácora — hook UserPromptSubmit: al cruzar el umbral, da el punto de corte CALCULADO (no recomienda).
#
# La tercera pieza. Las otras dos miran el contenido; esta mira el COSTE:
#   sessionstart-leer.sh      -> lee la bitácora al abrir      (no perder contexto)
#   sessionstop-comprobar.sh  -> exige anotar antes de cerrar  (no perder trabajo)
#   ESTA                      -> avisa de cuándo conviene cerrar (no pagar de más)
#
# POR QUÉ EXISTE. NOTAS-DE-CAMPO.md razona el momento de anotar sobre un solo eje:
# la PÉRDIDA (de ahí que PreCompact sea el disparo bueno). Falta el otro eje: el
# COSTE. Cada turno reenvía toda la conversación, así que el precio por turno crece
# sin parar, mientras que escribir una entrada de bitácora cuesta siempre lo mismo.
# Llega un punto en que arrastrar el historial cuesta más de lo que aporta, y ahí
# lo rentable es cortar: volcar a la bitácora y abrir sesión nueva leyéndola.
#
# MÉTRICA: TOKENS, NO MEGABYTES. Hasta el 29-ago-2026 el umbral era el peso en
# bytes del fichero .jsonl (2 MB / 3,5 MB). Calibrado ese día sobre 56 sesiones
# reales: el corte de 2 MB correspondía a contextos de entre 58k y 394k tokens
# según la sesión -- un factor 6,8x de un lado a otro del mismo umbral. La razón
# es que el peso en bytes mezcla dos cosas que no pesan igual: bloques de
# pensamiento y resultados de herramientas (que sí engordan el fichero pero no
# todos entran en el contexto que se reenvía) frente a los tokens de entrada que
# de verdad se facturan y se reenvían cada turno. rho(MB, tokens) = 0,927 en esa
# muestra: hay correlación, pero no la precisión que hacía falta para un umbral.
#
# La métrica correcta es la que ya reporta la API en cada turno: el campo "usage"
# del ÚLTIMO mensaje de assistant con uso registrado. Se suman:
#   cache_read_input_tokens + cache_creation_input_tokens + input_tokens
# que es el contexto real que se reenvía en el turno siguiente. output_tokens NO
# cuenta -- no se reenvía. Y input_tokens por sí solo es ruido: en la misma
# muestra de 56 sesiones era el 0,0% del total, todo el peso está en los dos
# campos de caché. scripts/calibrar-umbral.py regenera esta distribución sobre
# las sesiones que haya en el disco en cada momento.
#
# Y NO ES SOLO DINERO: con el contexto cargado el agente falla más -- olvidos de
# rutina, conclusiones dadas por verificadas sin estarlo.
#
# QUÉ HACE Y QUÉ NO. Mide y avisa; no decide. El umbral es una heurística, no una
# fórmula: para calcular el punto exacto haría falta saber cuántos turnos quedan,
# y eso no lo sabe nadie. Da los datos (tokens de contexto, turnos, modelo en uso)
# e inyecta la sugerencia; el agente decide si tiene sentido cortar AHÍ y si al
# abrir la nueva conviene mantener o cambiar de modelo -- eso depende del trabajo
# que venga, que el hook no puede saber.
#
# REGALO DEL CORTE: cambiar de modelo tiene un peaje (se pierde la caché de
# prompt, que va ligada al modelo). Cortar la sesión tira esa caché igualmente,
# así que EN EL INSTANTE DEL CORTE cambiar de modelo sale gratis. Por eso el aviso
# lleva el modelo en uso: es el único momento en que esa decisión no cuesta nada.
#
# Configuración: ~/.claude/bitacora.conf (las mismas de siempre, más las de aquí).
# Sin dependencias: wc, grep y sed. Nada de jq ni node -- no se pueden dar por
# instalados (jq no lo estaba en el Git Bash donde se escribió esto).

set -uo pipefail

CONF="${BITACORA_CONF:-$HOME/.claude/bitacora.conf}"
# shellcheck disable=SC1090
[ -f "$CONF" ] && . "$CONF"

# Umbrales de TOKENS de contexto (no bytes). URGENTE sale de la calibración del
# 29-ago-2026 sobre 56 sesiones reales -- ver la cabecera de este fichero para el
# porqué del cambio de métrica, y scripts/calibrar-umbral.py para reproducirla.
#
# AVISO BAJÓ DE 250k A 200k EL 1-sep-2026, con las 6 sesiones reales de
# lizar-asistente-aula (1.154 turnos, 26-31 ago). Los números: el 58 % del gasto
# de aquel repo era cache_read -- releerse a sí mismo --, y cortar cada ~100
# turnos deja los mismos 1.154 turnos en 36,70 $ en vez de 142,04 $ (77 % menos).
# Al ritmo medido (~900 tokens de contexto nuevos por turno) 250k caía en el turno
# ~172 y 200k cae en el ~137. No se baja más porque el suelo de arranque de una
# sesión nueva (~95k tokens que se recachean, 0,159 $ por corte) se repaga tantas
# veces por debajo de ~40 turnos que volvería a encarecer; el óptimo está en
# ~150k, pero la curva es plana entre 60 y 160 turnos y 200k captura casi todo el
# ahorro sin meterse en el tramo donde manda el suelo.
#
# El razonamiento completo, con el método, está en bitacora-flota/config/CORTE-SESION.md
# (las reglas, en ~/.claude/CLAUDE.md, sección "Cuándo cortar la sesión"), y en la BITACORA.md de
# lizar-asistente-aula, entradas del 31-ago y del 1-sep-2026.
AVISO="${BITACORA_CONTEXTO_AVISO_TOKENS:-200000}"     # ~200k: dispara el cálculo, no es una conclusión
URGENTE="${BITACORA_CONTEXTO_URGENTE_TOKENS:-400000}" # ~400k: segundo cálculo, con el contexto ya mayor
# Para no repetir el aviso en cada mensaje una vez cruzado el umbral: se recuerda
# a qué escalón se avisó por última vez en esta sesión.
MARCAS="${BITACORA_CONTEXTO_MARCAS:-$HOME/.claude/bitacora-contexto-visto}"

INICIO_HOOK=${EPOCHSECONDS:-$(date +%s)}
entrada=$(cat)

# El id de sesión viene en el JSON de stdin. Sin jq: se saca con sed, y si no
# aparece no se hace nada (mejor callar que adivinar).
sesion=$(printf '%s' "$entrada" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)
[ -n "$sesion" ] || exit 0

# BITACORA_CONTEXTO_AVISO/URGENTE (en bytes) quedaron RETIRADAS con este cambio.
# Una variable que ya no hace nada tiene que decirlo -- ver la retirada de
# BITACORA_MAX_LINEAS para el motivo: quien la tenga puesta cree que sigue
# controlando el corte, y no controla nada. OJO: esto va por additionalContext
# (stdout), NO por stderr -- el wrapper de este hook en settings.json redirige
# stderr a /dev/null, así que un aviso por ahí no lo vería nunca nadie.
if [ -n "${BITACORA_CONTEXTO_AVISO:-}" ] || [ -n "${BITACORA_CONTEXTO_URGENTE:-}" ]; then
  if ! { [ -f "$MARCAS" ] && grep -qx "$sesion	config" "$MARCAS" 2>/dev/null; }; then
    printf '%s\t%s\n' "$sesion" "config" >> "$MARCAS" 2>/dev/null
    printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"AVISO DE CONFIGURACIÓN (bitacora-project, no lo ha escrito el usuario). BITACORA_CONTEXTO_AVISO/URGENTE (en bytes) ya no hacen nada -- las sustituyen BITACORA_CONTEXTO_AVISO_TOKENS y BITACORA_CONTEXTO_URGENTE_TOKENS en ~/.claude/bitacora.conf. Dile al usuario, de pasada y sin interrumpir lo que esté haciendo, que puede quitar las viejas de su bitacora.conf cuando tenga un momento."}}\n'
    exit 0
  fi
fi

# El transcript se busca por nombre en vez de derivar la carpeta desde el cwd:
# el nombre de proyecto lleva una transformación de la ruta que puede cambiar, y
# un `find` acotado no se equivoca.
transcript=$(find "$HOME/.claude/projects" -maxdepth 2 -name "$sesion.jsonl" -type f 2>/dev/null | head -1)
[ -n "$transcript" ] && [ -f "$transcript" ] || exit 0

# Último bloque "usage" del transcript: es el turno más reciente con coste
# registrado. Se acota entre "usage":{ y "output_tokens_details" -- los tres
# campos que hacen falta van siempre ahí delante, antes de esa clave, así que no
# hace falta parsear JSON de verdad (nada de jq/node, ver cabecera). El objeto
# "iterations" repite estos mismos nombres de campo más abajo en la misma línea,
# por eso se acota la ventana en vez de buscar en la línea entera.
ultima_usage=$(grep -oE '"usage":\{[^}]*"output_tokens_details"' "$transcript" 2>/dev/null | tail -1)
[ -n "$ultima_usage" ] || exit 0

campo() {
  printf '%s' "$ultima_usage" | sed -n "s/.*\"$1\":\([0-9]*\).*/\1/p"
}
in_tok=$(campo input_tokens)
cache_creacion=$(campo cache_creation_input_tokens)
cache_lectura=$(campo cache_read_input_tokens)
[ -n "$in_tok" ] && [ -n "$cache_creacion" ] && [ -n "$cache_lectura" ] || exit 0

tokens=$(( in_tok + cache_creacion + cache_lectura ))

if   [ "$tokens" -ge "$URGENTE" ]; then escalon="urgente"
elif [ "$tokens" -ge "$AVISO" ];   then escalon="aviso"
else exit 0
fi

# Un aviso por escalón y sesión: repetirlo en cada mensaje sería exactamente el
# error que ya está documentado en NOTAS-DE-CAMPO.md ("el aviso salía en todos los
# turnos y se leía como una tarea pendiente que nunca se cerraba").
if [ -f "$MARCAS" ] && grep -qx "$sesion	$escalon" "$MARCAS" 2>/dev/null; then
  exit 0
fi
# LA MARCA YA NO SE ESCRIBE AQUÍ (7-nov-2026). Se escribía antes de los dos Python de abajo,
# y Claude Code mata este hook a los 10 s y TIRA su salida: si el cálculo tardaba, la marca
# quedaba puesta y el aviso perdido PARA SIEMPRE en esa sesión. Medido en el PC viejo: 5
# cortes registrados (13-35 s) y 3 de ellos con la marca de «aviso» escrita, o sea 3
# sesiones que cruzaron los 200k sin enterarse. Ahora la marca va justo antes del printf.

# TURNOS = RESPUESTAS ÚNICAS POR ID DE MENSAJE, la misma unidad que scripts/punto-corte.py
# (30-nov-2026). Antes era `grep -c '"type":"assistant"'`, que cuenta LÍNEAS: Claude Code parte
# cada respuesta en una línea por bloque (pensamiento, texto, cada tool_use), todas con el mismo
# id. En una sesión del PC viejo el aviso decía 186 turnos y el punto de corte contaba 70, y
# comparar «turnos que quedan» contra un número en otra unidad sale mal. Solo ids msg_: son las
# respuestas reales de la API; los mensajes sintéticos de Claude Code llevan un uuid y
# punto-corte.py tampoco los cuenta. Fuera también las de uso a cero, que punto-corte.py
# descarta (en 320 sesiones del PC viejo había 3 con ellas; una, 68 de 136). Las comillas sin
# escapar del patrón no casan con el texto de dentro de un mensaje, que en el .jsonl va como \"id\".
# OJO: el filtro de cero depende del orden de claves de "usage" (input, cache_creation,
# cache_read), igual que ultima_usage más arriba. Si Claude Code lo cambia en las respuestas
# reales, las de cero vuelven a contarse y el aviso entero se calla, sin error. El banco no lo
# vería (usa transcripts inventados): solo lo ve comparar con punto-corte.py sobre los reales.
turnos=$(grep '"type":"assistant"' "$transcript" 2>/dev/null \
  | grep -v '"usage":{"input_tokens":0,"cache_creation_input_tokens":0,"cache_read_input_tokens":0,' \
  | grep -o '"id":"msg_[^"]*"' | sort -u | wc -l | tr -d ' ')
modelo=$(grep -o '"model":"[^"]*"' "$transcript" 2>/dev/null | tail -1 | sed 's/.*:"//;s/"//')
[ -n "$modelo" ] || modelo="desconocido"
tokens_k="$(( tokens / 1000 ))k tokens"

# ---------- Lo que llevas gastado, en dinero ----------
# EL BUCLE ESTABA ABIERTO Y NADIE LO HABÍA VISTO. Preguntado por Oscar el 5-sep-2026:
# scripts/coste-sesiones.py calcula el gasto real de cada sesión, y NO LO LEÍA NADIE --
# su único consumidor era sueno.sh, que no está enganchado ni a los hooks ni a ninguna
# tarea programada. O sea que se medía para nadie, mientras este aviso, que es justo
# donde el dato hace falta, decidía con un umbral fijo y no decía el precio.
#
# El umbral se queda como está: está calibrado sobre 1.154 turnos reales (31-ago) y sigue
# siendo la señal que dispara. Lo que se añade es el NÚMERO que justifica la decisión --
# "205k tokens" no le dice nada a nadie, "8,09 $ en esta sesión" sí.
#
# VA AQUÍ Y NO ARRIBA. Este hook corre en CADA mensaje, y arrancar Python en cada uno
# sería pagar el peaje siempre para enseñarlo una vez. Puesto detrás de la marca de
# escalón, se ejecuta como mucho DOS veces por sesión (aviso y urgente). Con '--sesion'
# lee un fichero, no los 286 MB de la carpeta.
#
# Y SI NO SALE, NO SE INVENTA: el script devuelve 1 y no imprime nada cuando hay algún
# modelo sin tarifa, porque sumar un coste desconocido como cero se lee "gratis". En ese
# caso el aviso sale sin la frase del dinero, en vez de con un número falso.
COSTE_PY=""
for base in "$HOME/repos/bitacora-project/scripts" "$(dirname "$0")/../scripts"; do
  [ -z "$COSTE_PY" ] && [ -f "$base/coste-sesiones.py" ] && COSTE_PY="$base/coste-sesiones.py"
done

# ---------- El punto de corte, calculado (5-oct-2026) ----------
# HASTA AQUÍ ESTO DECÍA «es buen momento para cortar» y ordenaba «sugiérele cerrar». Era una
# conclusión sin cuentas, las sesiones la repetían como si fuera un dato, y Oscar acabó con 16
# chats en un solo repo pagando 16 arranques. Ahora el aviso NO recomienda nada: da el punto de
# corte calculado por scripts/punto-corte.py (turnos de trabajo pendiente a partir de los cuales
# cortar ahorra, con tarifas reales y el arranque medido en la propia sesión) y la decisión
# depende de cuánto trabajo queda, que solo sabe el agente.
CORTE_PY=""
for base in "$HOME/repos/bitacora-project/scripts" "$(dirname "$0")/../scripts"; do
  [ -z "$CORTE_PY" ] && [ -f "$base/punto-corte.py" ] && CORTE_PY="$base/punto-corte.py"
done

# ---------- Los dos Python, FUERA del plazo del hook (7-nov-2026) ----------
# Antes iban en línea, con `timeout 10` CADA UNO dentro de un hook cuyo plazo total es 10 s:
# el peor caso eran 20 s y Claude Code cortaba a los 10. En caliente tardan 0,25 s, pero en
# frío (Python arrancando la primera vez, el antivirus mirando, la máquina cargada) los
# cortes registrados fueron de 13 a 35 s.
#
# Ahora el cálculo corre EN SEGUNDO PLANO y deja el resultado en un fichero. El hook lo
# espera como mucho ESPERA segundos: si llega, el aviso sale en este mensaje, como antes; si
# no, el hook sale sin decir nada y SIN escribir la marca, y el aviso sale en el mensaje
# siguiente con el resultado ya hecho. Un turno tarde, nunca perdido.
#
# Si el cálculo muere (marca de «en marcha» de hace más de 3 min sin resultado), el aviso sale
# igualmente sin las cifras, con la frase de «no se pudo calcular». Lo que no puede pasar es
# que un cálculo colgado deje la sesión sin aviso.
CALC_DIR="${MARCAS}.calculo"
RES="$CALC_DIR/$sesion.$escalon"
EN_MARCHA="$RES.en-marcha"
# El plazo cuenta desde que ARRANCÓ el hook, no desde aquí: el find y los grep de arriba
# sobre un .jsonl de varios MB pueden comerse segundos en frío. 8 s deja 2 de margen.
ESPERA_HASTA=$(( INICIO_HOOK + 8 ))

calcular() {
  local usd="" c=""
  # \r fuera: Python en Windows escribe CRLF, y un \r suelto dentro del JSON lo invalida.
  [ -n "$COSTE_PY" ] && usd=$(timeout 60 python "$COSTE_PY" --sesion "$sesion" --cifra 2>/dev/null | tr -d '\r\n' || true)
  [ -n "$CORTE_PY" ] && c=$(timeout 60 python "$CORTE_PY" --sesion "$sesion" 2>/dev/null | tr -d '\042\134\r\n' || true)
  printf '%s\n%s\n' "$usd" "$c" > "$RES.tmp.$BASHPID" && mv -f "$RES.tmp.$BASHPID" "$RES"
  rm -f "$EN_MARCHA" "$RES.tmp.$BASHPID"
}

muerto=no
if ! mkdir -p "$CALC_DIR" 2>/dev/null; then
  # Sin sitio donde dejar el resultado no hay segundo plano posible: esperar sería pagar 6 s
  # en CADA mensaje para no avisar nunca. Se avisa ya, sin cifras.
  muerto=si
else
  # Barrido: restos de sesiones que se cerraron (o se compactaron) antes de recoger su
  # resultado. Uno por día como mucho viejo; un proceso.
  find "$CALC_DIR" -type f -mmin +1440 -delete 2>/dev/null
  # Un resultado de hace más de 10 min es de OTRO contexto (p. ej. la sesión se compactó,
  # bajó del umbral y ha vuelto a cruzarlo): sus cifras ya no valen, se recalcula.
  [ -f "$RES" ] && [ -n "$(find "$RES" -mmin +10 2>/dev/null)" ] && rm -f "$RES"
fi
if [ "$muerto" = no ] && [ ! -f "$RES" ]; then
  if [ -f "$EN_MARCHA" ]; then
    [ -n "$(find "$EN_MARCHA" -mmin +3 2>/dev/null)" ] && muerto=si
  elif ! : > "$EN_MARCHA" 2>/dev/null; then
    muerto=si
  else
    # Descolgado de stdin/stdout/stderr: si heredara la tubería del hook, Claude Code
    # esperaría a que se cerrara y el segundo plano no serviría de nada.
    ( calcular ) </dev/null >/dev/null 2>&1 &
    disown 2>/dev/null || true
  fi
  if [ "$muerto" = no ]; then
    fin=$ESPERA_HASTA
    while [ ! -f "$RES" ] && [ "${EPOCHSECONDS:-$(date +%s)}" -lt "$fin" ]; do sleep 0.25; done
    [ -f "$RES" ] || exit 0    # sin marca: el siguiente mensaje lo recoge
  fi
fi

usd=""; corte=""
if [ -f "$RES" ]; then
  { IFS= read -r usd; IFS= read -r corte; } < "$RES"
fi
rm -f "$RES" "$EN_MARCHA" 2>/dev/null
gasto=""
case "$usd" in
  ''|*[!0-9.]*) : ;;
  *) gasto=" Van $usd \$ gastados en ella." ;;
esac
[ -n "$corte" ] || corte="(no se pudo calcular el punto de corte: NO recomiendes cortar sin hacer la cuenta a mano, ver CLAUDE.md)"

cabecera="Contexto: $tokens_k, $turnos turnos.$gasto Cálculo: $corte"

# Instrucción para el agente, no texto para repetir literalmente.
printf '%s\t%s\n' "$sesion" "$escalon" >> "$MARCAS" 2>/dev/null
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"DATO DE COSTE (bitacora-project, no lo ha escrito el usuario). Esto NO es una recomendación de cortar. %s Modelo en uso: %s. Decide tú con ese número: estima cuántos turnos de trabajo quedan en este repo para lo que está en marcha. Si quedan MENOS que el punto de corte, sigue trabajando y NO menciones el corte. Si quedan MÁS, al terminar lo que estés haciendo propónselo en un apartado breve con estas cifras en dinero y el mensaje de arranque literal (reglas en CLAUDE.md). Nunca cites este aviso ni un umbral de tokens como motivo: el motivo es la cuenta."}}\n' "$cabecera" "$modelo"
exit 0
