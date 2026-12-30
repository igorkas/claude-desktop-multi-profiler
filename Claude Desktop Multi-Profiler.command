#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
#  Claude Desktop Multi-Profiler
#  Run several Claude Desktop accounts side by side, each with its own Dock icon.
#
#  Each profile is a tiny wrapper app in ~/Applications/Claude Profiles that
#  starts your one installed copy of Claude with its own data folder (where the
#  login, chats and settings live). Claude itself is never copied or changed.
#
#  Run it by double-clicking, or:  bash "Claude Desktop Multi-Profiler.command"
#  Works with the bash and tools that ship with macOS. Nothing to install.
#
#  Not made by or affiliated with Anthropic. Claude is a trademark of Anthropic.
#  MIT License. Copyright (c) 2026 Serelic
# ─────────────────────────────────────────────────────────────────────────────

set -u

APP_TITLE="Claude Desktop Multi-Profiler"
VERSION="1.3.1"
DEST="${CLAUDE_PROFILES_DIR:-$HOME/Applications/Claude Profiles}"
SUPPORT="$HOME/Library/Application Support"
DEFAULT_DATA="$SUPPORT/Claude"
ID_PREFIX="local.claude-profile"

# Read answers from the keyboard even when the script itself is piped in.
if (exec </dev/tty) 2>/dev/null; then IN=/dev/tty; else IN=/dev/stdin; fi
# Animate only when a person is watching. NO_ANIM=1 turns it off.
if [ -t 1 ] && [ -z "${NO_ANIM:-}" ] && [ -z "${NO_COLOR:-}" ]; then ANIM=1; else ANIM=0; fi

# ── Colors ──────────────────────────────────────────────────────────────────
if [ -n "${NO_COLOR:-}" ]; then
  ESC=""; RESET=""; BOLD=""; DIM=""
else
  ESC=$'\033'; RESET="${ESC}[0m"; BOLD="${ESC}[1m"; DIM="${ESC}[2m"
fi
case "${COLORTERM:-}" in truecolor|24bit) TRUECOLOR=1 ;; *) TRUECOLOR=0 ;; esac
case "${TERM_PROGRAM:-}" in iTerm.app|WezTerm|ghostty|vscode) TRUECOLOR=1 ;; esac

cube() { if [ "$1" -lt 48 ]; then CUBE=0; elif [ "$1" -lt 115 ]; then CUBE=1; else CUBE=$(( ($1 - 35) / 40 )); fi; }

# color_code 38|48 HEX sets CODE to the escape code for that text (38) or background (48)
# color: true color, or the closest of 256. It runs no subshells, so animation stays smooth.
color_code() {
  CODE=""; [ -z "$ESC" ] && return 0
  local h=$2 r g b n; r=$((16#${h:0:2})); g=$((16#${h:2:2})); b=$((16#${h:4:2}))
  if [ "$TRUECOLOR" = 1 ]; then CODE="${ESC}[$1;2;$r;$g;${b}m"
  else cube $r; n=$((16 + 36 * CUBE)); cube $g; n=$((n + 6 * CUBE)); cube $b; CODE="${ESC}[$1;5;$((n + CUBE))m"; fi
}
fg() { color_code 38 "$1"; printf '%s' "$CODE"; }
bg() { color_code 48 "$1"; printf '%s' "$CODE"; }

ACCENT="D97757"
C_ACC="$(fg $ACCENT)"
C_OK="$(fg 6BBF7A)"
C_WARN="$(fg E0B04A)"
C_ERR="$(fg E06666)"
C_MUTED="$(fg 8A8A8A)"
C_FACE="$(fg F4EBD9)"
C_STAR="$(fg FFD75E)"

# ── Palette ─────────────────────────────────────────────────────────────────
PAL_NAME=( "Gold"   "Olive"  "Sage"   "Forest" "Teal"   "Sky"    "Navy"   "Indigo"
           "Lavender" "Plum" "Rose"   "Crimson" "Orange" "Slate" "Graphite" )
PAL_HEX=(  "C3A778" "7C6729" "7E9C7A" "3D6B4F" "2C7A7B" "4A90C9" "2C4770" "5856D6"
           "9A86C8" "7B3F6E" "CF6A87" "B23A3A" "E0874F" "5E6A78" "333333" )
BLANK_HEX="9A9A9A"  # a wizard whose profile has no color yet
NONE_HEX="D97757"   # how a profile with Claude's unchanged icon is shown in this script

# Icon styles: what each profile's Dock icon looks like.
STY_ID=(   outline  dot  label  corner  recolor  letter  plain )
STY_NAME=( "Outline" "Dot" "Ribbon" "Corner" "Recolor" "Letter" "Unchanged" )
STY_DESC=( "a colored ring around Claude's icon"
           "a colored dot in the corner of Claude's icon"
           "a ribbon around Claude's icon with the profile's name"
           "a colored letter tile in the corner, with a white border"
           "Claude's icon repainted in your color"
           "a plain colored square with the first letter"
           "Claude's own icon, no changes" )

swatch() { printf '%s  %s' "$(bg "$1")" "$RESET"; }

# ── The wizard ──────────────────────────────────────────────────────────────
# He makes a copy of himself for every profile. Hat and robe take the profile color.
# Every line is 11 columns wide so copies line up side by side.
EYES='o'   # o open, - blinking, ^ happy
SPARKS=""  # animation frame for sparkles between the wizards; empty = none
EOL=""     # set to "clear to end of line" while the wizards are pinned
wiz_tmpl() {
  case $1 in
    1) REPLY='       {t}▄▖{0} {a}*{0}' ;;
    2) REPLY='   {t}▗▟██▛▘{0}  ' ;;
    3) REPLY=' {t}▄▄█████▄▄{0} ' ;;
    4) REPLY="  {f}( $EYES $EYES ){0}  " ;;
    5) REPLY=' {t}▐{f}\\\|///{t}▌{0} ' ;;
    6) REPLY=' {t}▟███████▙{0} ' ;;
  esac
}
poof_tmpl() {
  case $1 in
    1) REPLY='   {a}.{0}  {a}*{0}  {a}.{0} ' ;;
    2) REPLY='    {f}.--.{0}   ' ;;
    3) REPLY='  {f}({0}      {f}){0} ' ;;
    4) REPLY=' {f}({0}   {a}**{0}   {f}){0}' ;;
    5) REPLY="  {f}\`-.__.-'{0} " ;;
    6) REPLY='   {a}*{0}  {a}.{0}  {a}*{0} ' ;;
  esac
}
paint() { # paint TEMPLATE HEX → sets OUT to the line in color
  OUT=$1; color_code 38 "$2"
  OUT=${OUT//'{t}'/$CODE}; OUT=${OUT//'{f}'/$C_FACE}; OUT=${OUT//'{a}'/$C_STAR}; OUT=${OUT//'{0}'/$RESET}
}
wiz_row() { # wiz_row INDENT HEX|HEX/EYES|poof|- ... → six lines of wizards side by side
  local n c i line pad eyes=$EYES; printf -v pad '%*s' "$1" ''; shift
  for n in 1 2 3 4 5 6; do
    line=$pad; i=0
    if [ -n "$SPARKS" ] && [ -n "$pad" ]; then sparkle $((SPARKS % 4)) $n; line="$C_STAR$SP_L$RESET"; fi
    for c in "$@"; do
      EYES=$eyes
      case $c in
        poof) poof_tmpl $n; paint "$REPLY" FFFFFF ;;
        -)    OUT='           ' ;;
        */*)  EYES=${c#*/}; wiz_tmpl $n; paint "$REPLY" "${c%/*}" ;;
        *)    wiz_tmpl $n; paint "$REPLY" "$c" ;;
      esac
      SP_R='  '
      if [ -n "$SPARKS" ]; then sparkle $(((SPARKS + i) % 4)) $n; fi
      line="$line$OUT$C_STAR$SP_R$RESET"; i=$((i + 1))
    done
    printf '%s%s\n' "$line" "$EOL"
  done
  EYES=$eyes
}

# Sparkles twinkle in the two columns on each side of him: "left|right" for each line.
sparkle() { # sparkle FRAME LINE → sets SP_L and SP_R
  case $1$2 in
    01) SP_L=' .' SP_R='  ' ;; 02) SP_L='  ' SP_R='* ' ;; 03) SP_L='* ' SP_R='  ' ;; 04) SP_L='  ' SP_R=' .' ;; 05) SP_L='. ' SP_R='  ' ;; 06) SP_L='  ' SP_R='+ ' ;;
    11) SP_L='* ' SP_R='  ' ;; 12) SP_L='  ' SP_R=' .' ;; 13) SP_L='  ' SP_R='+ ' ;; 14) SP_L=' +' SP_R='  ' ;; 15) SP_L='  ' SP_R='* ' ;; 16) SP_L='. ' SP_R='  ' ;;
    21) SP_L='  ' SP_R=' +' ;; 22) SP_L='+ ' SP_R='  ' ;; 23) SP_L='  ' SP_R=' .' ;; 24) SP_L='. ' SP_R='* ' ;; 25) SP_L='  ' SP_R='  ' ;; 26) SP_L=' *' SP_R='  ' ;;
    31) SP_L='  ' SP_R='. ' ;; 32) SP_L=' *' SP_R='  ' ;; 33) SP_L='. ' SP_R=' *' ;; 34) SP_L='  ' SP_R='  ' ;; 35) SP_L=' +' SP_R=' .' ;; 36) SP_L='  ' SP_R='  ' ;;
    *)  SP_L='  ' SP_R='  ' ;;
  esac
}
wiz_frame() { # wiz_frame HEX FRAME|none "line" "line" "line" "line" → wizard with text to his right
  local hex=$1 f=$2 n text; shift 2
  for n in 1 2 3 4 5 6; do
    case $n in 2) text=${1:-} ;; 3) text=${2:-} ;; 4) text=${3:-} ;; 5) text=${4:-} ;; *) text= ;; esac
    sparkle "$f" $n; wiz_tmpl $n; paint "$REPLY" "$hex"
    printf '%s%s%s%s%s%s%s  %s\n' "$C_STAR" "$SP_L" "$RESET" "$OUT" "$C_STAR" "$SP_R" "$RESET" "$text"
  done
}

# ── Animation ───────────────────────────────────────────────────────────────
TTY_SAVED=""
up() { printf '%s[%dA' "$ESC" "$1"; }
anim_begin() { # hide the cursor, and don't let stray typing scribble over the picture
  if [ "$IN" = /dev/tty ]; then TTY_SAVED="$(stty -g </dev/tty 2>/dev/null)"; stty -echo </dev/tty 2>/dev/null; fi
  printf '%s[?25l' "$ESC"
}
anim_end() { # throw away keys pressed during the animation, so they don't answer the next question
  [ -n "$TTY_SAVED" ] && { stty -icanon min 0 time 0 </dev/tty; cat </dev/tty >/dev/null; stty "$TTY_SAVED" </dev/tty; } 2>/dev/null
  TTY_SAVED=""
  [ -n "$ESC" ] && printf '%s[?25h' "$ESC"
  return 0
}
# ── Pinned header ───────────────────────────────────────────────────────────
# The wizards and the current step stay in the top 8 lines. Only the lines below scroll.
# Small windows, NO_COLOR and piped output get plain scrolling text instead.
PIN=0; PIN_H=8; HEAD=""; CROWD=(); ROWS=24; COLS=80
measure() {
  read -r ROWS COLS <<<"$(stty size <"$IN" 2>/dev/null)"
  [ "${ROWS:-0}" -gt 0 ] && [ "${COLS:-0}" -gt 0 ] || { ROWS=24; COLS=80; }
}
pin_begin() {
  measure
  [ -t 1 ] && [ -n "$ESC" ] && [ "$ROWS" -ge 22 ] && [ "$COLS" -ge 74 ] || return 0
  PIN=1; EOL="${ESC}[K"
}
pin_end() { # let the whole window scroll again, leaving the cursor where it is
  [ "$PIN" = 1 ] && printf '%s7%s[r%s8' "$ESC" "$ESC" "$ESC"
  PIN=0; EOL=""
  return 0
}
pin_body() { printf '%s[%d;1H%s[J' "$ESC" $((PIN_H + 1)) "$ESC"; }   # go to the first line below the header and clear
pin_draw() { # redraw the wizards and the step, without moving the cursor
  [ "$PIN" = 1 ] || return 0
  # Drawn as one piece, so nothing flickers.
  printf '%s' "${ESC}7${ESC}[H$(wiz_row 2 "${CROWD[@]}"
    printf '  %s✻%s %s%s%s%s\n' "$C_ACC" "$RESET" "$BOLD" "$HEAD" "$RESET" "$EOL"
    rule)${ESC}8"
}
page() { # page "title" ["title for plain scrolling text", or "" for just a blank line]
  if [ "$PIN" = 0 ]; then
    if [ -n "${2-$1}" ]; then header "${2-$1}"; else echo; [ "$CAN_BACK" = 1 ] && note "(esc to go back)"; fi
    return 0
  fi
  measure   # the window may have been resized
  if [ "$ROWS" -lt 22 ] || [ "$COLS" -lt 74 ]; then pin_end; clear; header "$1"; return 0; fi
  HEAD=$1
  printf '%s[%d;%dr' "$ESC" $((PIN_H + 1)) "$ROWS"; pin_body
  if [ "$ANIM" = 1 ]; then EYES='-'; pin_draw; sleep 0.12; EYES='o'; fi
  pin_draw
}
crowd() { # crowd N [EYES-FOR-THE-REST] → the wizards of profiles 1..N, happy, then any others. Shows five at most.
  local n=$1 i first=0; CROWD=()
  [ "$n" -ge 5 ] && first=$((n - 4))
  [ $first -gt $((COUNT - 5)) ] && first=$((COUNT > 5 ? COUNT - 5 : 0))
  for ((i = first; i < COUNT && i < first + 5; i++)); do
    if [ $i -lt "$n" ]; then CROWD+=("$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")/^")
    elif [ $i -eq "$n" ]; then CROWD+=("${2:-$BLANK_HEX}")
    elif [ -n "${2:-}" ]; then CROWD+=("$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")/o"); fi
  done
  return 0
}
wiz_arrive() { # the wizard for the next profile poofs in at the end of the row
  [ "$PIN" = 1 ] && [ "$ANIM" = 1 ] || return 0
  local last=$((${#CROWD[@]} - 1)) hex; hex=${CROWD[$last]}
  anim_begin; CROWD[$last]=poof; pin_draw; sleep 0.35; CROWD[$last]=$hex; anim_end
}

wiz_leave() { # going back to the previous profile: the newest wizard poofs away
  [ "$PIN" = 1 ] && [ "$ANIM" = 1 ] || return 0
  anim_begin; CROWD[$((${#CROWD[@]} - 1))]=poof; pin_draw; sleep 0.3; anim_end
}

wiz_eyes_at() { case $(($1 % 8)) in 5) EYES='-' ;; *) EYES='o' ;; esac; }

wiz_intro() { # one wizard blinks, a poof on each side, then three wizards blink and smile
  if [ "$ANIM" = 0 ]; then wiz_row 2 4A90C9 C3A778 7B3F6E; return; fi
  local e
  anim_begin
  EYES='o'; wiz_row 2 - C3A778 -; sleep 0.6
  for e in - o; do EYES=$e; up 6; wiz_row 2 - C3A778 -; sleep 0.15; done
  sleep 0.3
  up 6; wiz_row 2 poof C3A778 poof; sleep 0.4
  for e in o - o ^; do EYES=$e; up 6; wiz_row 2 4A90C9 C3A778 7B3F6E; sleep 0.18; [ $e = o ] && sleep 0.25; done
  EYES='o'
  anim_end
}
wiz_cheer() { # wiz_cheer HEX "line" ... → he blinks, sparkles, and ends up happy
  local hex=$1 i=0 e; shift
  if [ "$PIN" = 1 ]; then
    # Pinned: he changes into his new color up top, with the details below.
    CROWD[$((${#CROWD[@]} - 1))]=$hex
    echo; for e in "$@"; do say "$e"; done
    if [ "$ANIM" = 1 ]; then
      anim_begin
      for e in o o - o o - ^ ^ ^ ^; do EYES=$e; SPARKS=$i; pin_draw; i=$((i + 1)); sleep 0.15; done
      anim_end
    fi
    EYES='^'; SPARKS=""; pin_draw; EYES='o'
    return 0
  fi
  if [ "$ANIM" = 1 ]; then
    anim_begin
    for e in o o - o o - ^ ^ ^ ^; do
      [ $i -gt 0 ] && up 6
      EYES=$e; wiz_frame "$hex" $((i % 4)) "$@"; i=$((i + 1)); sleep 0.15
    done
    up 6
  fi
  EYES='^'; wiz_frame "$hex" 0 "$@"; EYES='o'
  [ "$ANIM" = 1 ] && anim_end
  return 0
}

# Fireworks: a small grid of colored cells, redrawn each frame, with the wizards watching below.
FW_W=64; FW_H=10
fw_plot() { # fw_plot COL ROW CHAR COLORCODE
  [ "$1" -ge 0 ] && [ "$1" -lt $FW_W ] && [ "$2" -ge 0 ] && [ "$2" -lt $FW_H ] && CELL[$(($2 * FW_W + $1))]="$4$3$RESET"
  return 0
}
fw_points() { # fw_points X Y COLORCODE "dx dy char" ...
  local x=$1 y=$2 c=$3 p dy; shift 3
  # Split by hand: an unquoted * would turn into file names.
  for p in "$@"; do dy=${p#* }; dy=${dy%% *}; fw_plot $((x + ${p%% *})) $((y + dy)) "${p##* }" "$c"; done
}
fw_burst() { # fw_burst COL ROW AGE COLORCODE → one firework, AGE frames after launch
  local x=$1 y=$2 age=$3 c=$4 r
  # Columns are about half as wide as rows are tall, so everything spreads twice as far sideways.
  case $age in
    0|1|2|3) r=$((FW_H - 1 - (FW_H - 1 - y) * age / 4))
      fw_points $x $r "$C_STAR" "0 0 |"; fw_points $x $((r + 1)) "$C_MUTED" "0 0 ." ;;
    4) fw_points $x $y "$C_STAR" "0 0 *" ;;
    5) fw_points $x $y "$c" "-1 -1 \\" "0 -1 |" "1 -1 /" "-2 0 -" "2 0 -" "-1 1 /" "0 1 |" "1 1 \\"
       fw_points $x $y "$C_STAR" "0 0 *" ;;
    6) fw_points $x $y "$c" "-4 -2 *" "0 -2 *" "4 -2 *" "-2 -1 \\" "0 -1 |" "2 -1 /" "-6 0 *" "-4 0 -" "-2 0 -" \
         "2 0 -" "4 0 -" "6 0 *" "-2 1 /" "0 1 |" "2 1 \\" "-4 2 *" "0 2 *" "4 2 *"
       fw_points $x $y "$C_STAR" "0 0 +" ;;
    7) fw_points $x $y "$c" "-5 -3 *" "0 -3 *" "5 -3 *" "-7 -1 *" "7 -1 *" "-8 0 *" "8 0 *" "-7 1 *" "7 1 *" "-5 3 *" "0 3 *" "5 3 *" \
         "-4 -2 \\" "4 -2 /" "0 -2 |" "-4 2 /" "4 2 \\" "0 2 |" "-5 0 -" "5 0 -"
       fw_points $x $y "$C_STAR" "-2 -1 ." "2 -1 ." "-2 1 ." "2 1 ." ;;
    8) fw_points $x $y "$c" "-5 -3 +" "0 -3 +" "5 -3 +" "-7 -1 +" "7 -1 +" "-8 0 +" "8 0 +" "-7 1 +" "7 1 +" "-5 3 +" "0 3 +" "5 3 +"
       fw_points $x $y "$C_STAR" "-3 -2 ." "3 -2 ." "-5 0 ." "5 0 ." "-3 2 ." "3 2 ." ;;
    9)  fw_points $x $y "$c" "-6 -2 ." "0 -2 ." "6 -2 ." "-8 0 ." "8 0 ." "-9 1 ." "9 1 ." "-6 3 ." "0 4 ." "6 3 ." ;;
    10) fw_points $x $y "$C_MUTED" "-6 -1 ." "6 -1 ." "-9 2 ." "9 2 ." "-6 4 ." "6 4 ." ;;
  esac
  return 0
}
fireworks() { # fireworks HEX... → a short show in the profile colors
  [ "$ANIM" = 1 ] || return 0
  measure
  [ "$ROWS" -ge $((FW_H + 8)) ] && [ "$COLS" -ge 70 ] || return 0
  local hexes=("$@") codes=() h f i row line crowd CELL tall=$((FW_H + 6))
  [ "$PIN" = 1 ] && tall=$FW_H   # the wizards are already up top
  for h in "${hexes[@]}" FFD75E; do color_code 38 "$h"; codes+=("$CODE"); done
  # Each show entry: launch frame, column, height it bursts at.
  local show=("0 14 3" "3 46 3" "7 30 4" "10 10 4" "12 54 4" "15 24 3" "17 41 3" "21 11 3" "21 32 4" "21 53 3")
  crowd=("${hexes[@]:0:5}")
  anim_begin
  for ((f = 0; f < 33; f++)); do
    [ $f -gt 0 ] && up $tall
    CELL=()
    for i in "${!show[@]}"; do
      set -- ${show[$i]}
      fw_burst "$2" "$3" $((f - $1)) "${codes[$((i % ${#codes[@]}))]}"
    done
    for ((row = 0; row < FW_H; row++)); do
      line='  '
      for ((i = row * FW_W; i < (row + 1) * FW_W; i++)); do line="$line${CELL[$i]:- }"; done
      printf '%s\n' "$line"
    done
    if [ $((f % 9)) -eq 7 ]; then EYES='-'; elif [ $f -lt 5 ]; then EYES='o'; else EYES='^'; fi
    if [ "$PIN" = 1 ]; then CROWD=("${crowd[@]}"); SPARKS=$((f / 2)); pin_draw; else wiz_row 2 "${crowd[@]}"; fi
    sleep 0.09
  done
  up $tall; printf '%s[J' "$ESC"
  EYES='o'; SPARKS=""
  anim_end
}

CAN_BACK=0   # 1 while Esc goes back to the previous question
rule()   { [ "$CAN_BACK" = 1 ] && { printf '  %s──────────────────────────────────────── esc to go back ──%s%s\n' "$C_MUTED" "$RESET" "$EOL"; return; };
           printf '  %s%s%s\n' "$C_MUTED" "──────────────────────────────────────────────────────────" "$RESET"; }
say()    { printf '  %s\n' "$*"; }
note()   { printf '  %s%s%s\n' "$C_MUTED" "$*" "$RESET"; }
ok()     { printf '  %s✔%s %s\n' "$C_OK" "$RESET" "$*"; }
warn()   { printf '  %s!%s %s\n' "$C_WARN" "$RESET" "$*"; }
fail()   { printf '\n  %s✖ %s%s\n\n' "$C_ERR" "$*" "$RESET"; exit 1; }
header() { printf '\n  %s✻%s %s%s%s\n' "$C_ACC" "$RESET" "$BOLD" "$*" "$RESET"; rule; }

# Esc works because the keyboard is told to hand over the line when Esc is pressed, just like
# Return. macOS still does the line editing, so Delete, paste and drag-and-drop work as usual.
KEYS=0; TTY_ORIG=""; TTY_ASK=""; ESC_KEY=$'\033'
keys_begin() {
  [ "$IN" = /dev/tty ] || return 0
  TTY_ORIG="$(stty -g </dev/tty 2>/dev/null)" && stty eol '^[' </dev/tty 2>/dev/null && TTY_ASK="$(stty -g </dev/tty)" && KEYS=1
  return 0
}
keys_end() { [ -n "$TTY_ORIG" ] && stty "$TTY_ORIG" </dev/tty 2>/dev/null; TTY_ORIG=""; KEYS=0; return 0; }

ask() { # ask "Prompt" default  → sets REPLY; returns 1 if the person pressed Esc to go back
  local prompt=$1 def=${2:-} more
  while :; do
    if [ -n "$def" ]; then printf '  %s›%s %s %s[%s]%s ' "$C_ACC" "$RESET" "$prompt" "$C_MUTED" "$def" "$RESET"
    else printf '  %s›%s %s ' "$C_ACC" "$RESET" "$prompt"; fi
    if [ "$KEYS" = 1 ]; then
      REPLY="$(dd bs=4096 count=1 </dev/tty 2>/dev/null; printf x)"; REPLY=${REPLY%x}
      if [ -z "$REPLY" ]; then echo; fail "No answer given."; fi
      case "$REPLY" in *"$ESC_KEY"*)
        # Arrow keys start with Esc too, but more characters follow right away. Those are ignored.
        more="$(stty -icanon -echo min 0 time 1 </dev/tty; dd bs=64 count=1 </dev/tty 2>/dev/null)"
        stty "$TTY_ASK" </dev/tty
        if [ -n "$ESC" ]; then printf '\r%s[K' "$ESC"; else echo; fi
        case "$more" in '['*|O*) continue ;; esac
        [ "$CAN_BACK" = 1 ] || continue
        [ "$PIN" = 0 ] && note "← Going back"
        return 1 ;;
      esac
    elif ! IFS= read -r REPLY <"$IN"; then echo; fail "No answer given. Run the script in Terminal to answer its questions."; fi
    break
  done
  REPLY="$(printf '%s' "$REPLY" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  [ -z "$REPLY" ] && REPLY=$def
  return 0
}
yes_no() { # yes_no "Question" y|n  → returns 0 for yes, 1 for no, 2 for Esc
  local q=$1 def=${2:-n} hint
  if [ "$def" = y ]; then hint="Y/n"; else hint="y/N"; fi
  while :; do
    ask "$q ($hint)" "" || return 2
    case "$(printf '%s' "${REPLY:-$def}" | tr '[:upper:]' '[:lower:]')" in
      y|yes) return 0 ;; n|no) return 1 ;; *) warn "Please answer y or n." ;;
    esac
  done
}

cast() { # cast "message" HEX command... → the wizard conjures while the command runs
  local msg=$1 hex=$2 i=0 pid rc; shift 2
  "$@" >/dev/null 2>&1 &
  pid=$!
  if [ "$ANIM" = 1 ] && [ "$PIN" = 1 ]; then
    anim_begin
    printf '    Conjuring %s%s%s' "$BOLD" "$msg" "$RESET"
    while kill -0 "$pid" 2>/dev/null || [ $i -lt 8 ]; do
      wiz_eyes_at $i; SPARKS=$i; pin_draw
      i=$((i + 1)); sleep 0.14
    done
    EYES='o'; SPARKS=""; printf '\r%s' "$EOL"
    anim_end
  elif [ "$ANIM" = 1 ]; then
    anim_begin
    # Always play at least one full round, even if the work is quicker.
    while kill -0 "$pid" 2>/dev/null || [ $i -lt 8 ]; do
      [ $i -gt 0 ] && up 6
      wiz_eyes_at $i
      wiz_frame "$hex" $((i % 4)) "" "Conjuring ${BOLD}$msg${RESET}" "" ""
      i=$((i + 1)); sleep 0.14
    done
    up 6; printf '%s[J' "$ESC"
    anim_end
  fi
  wait "$pid"; rc=$?
  if [ $rc -eq 0 ]; then ok "$msg"; else printf '  %s✖%s %s\n' "$C_ERR" "$RESET" "$msg"; fi
  return $rc
}

WORK=""
cleanup() { anim_end; keys_end; pin_end; [ -n "$WORK" ] && rm -rf "$WORK"; return 0; }
trap cleanup EXIT
trap '[ "$PIN" = 1 ] && pin_body; echo; fail "Stopped. Nothing was left half-made."' INT

xml() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
tilde() { case "$1" in "$HOME"*) printf '~%s' "${1#"$HOME"}" ;; *) printf '%s' "$1" ;; esac; }
lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
style_index() { local i; for i in "${!STY_ID[@]}"; do [ "${STY_ID[$i]}" = "$1" ] && { echo "$i"; return; }; done; echo 0; }
shown_hex() { if [ "$1" = plain ]; then echo "$NONE_HEX"; else echo "$2"; fi; } # shown_hex STYLE COLOR

# ── Find Claude ─────────────────────────────────────────────────────────────
find_claude() {
  local c
  for c in "${CLAUDE_APP:-}" "/Applications/Claude.app" "$HOME/Applications/Claude.app"; do
    [ -n "$c" ] && [ -f "$c/Contents/Info.plist" ] && { echo "$c"; return; }
  done
  c="$(mdfind "kMDItemCFBundleIdentifier == 'com.anthropic.claudefordesktop'" 2>/dev/null | grep -v '/Claude Profiles/' | head -1)"
  [ -n "$c" ] && echo "$c"
}

# ── The icon painter (JavaScript for macOS, run by osascript) ───────────────
write_painter() {
cat > "$WORK/icon.js" <<'JS'
ObjC.import('AppKit'); ObjC.import('CoreImage');
// icon.js <claude-1024.png> <out.png> <style> <hex> <label>
// style: outline | dot | label | corner | recolor | letter
// Draws one 1024x1024 icon. Claude's own artwork is never redrawn except by "recolor".
const SIZE = 1024, SQ = [100, 100, 824, 824], RADIUS = 184;
const lin = c => { c /= 255; return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); };
const rgb = hex => [0, 2, 4].map(i => parseInt(hex.substr(i, 2), 16));
const lum = c => (0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]);
const sq = () => $.NSMakeRect(SQ[0], SQ[1], SQ[2], SQ[3]);
const color = c => $.NSColor.colorWithSRGBRedGreenBlueAlpha(c[0] / 255, c[1] / 255, c[2] / 255, 1);
const WHITE = [255, 255, 255], INK = [38, 34, 30];

function save(rep, out) {
  rep.representationUsingTypeProperties($.NSBitmapImageFileTypePNG, $({})).writeToFileAtomically(out, true);
}

// A fixed 1024x1024 sRGB canvas, the same on Retina and non-Retina Macs.
function canvas(draw) {
  const rep = $.NSBitmapImageRep.alloc.initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(
    null, SIZE, SIZE, 8, 4, true, false, 'NSCalibratedRGBColorSpace', 0, 0);
  const srgb = rep.bitmapImageRepByRetaggingWithColorSpace($.NSColorSpace.sRGBColorSpace);
  const ctx = $.NSGraphicsContext.graphicsContextWithBitmapImageRep(srgb);
  $.NSGraphicsContext.saveGraphicsState;
  $.NSGraphicsContext.setCurrentContext(ctx);
  ctx.imageInterpolation = $.NSImageInterpolationHigh;
  draw();
  ctx.flushGraphics;
  $.NSGraphicsContext.restoreGraphicsState;
  return srgb;
}

function drawBase(path) {
  const img = $.NSImage.alloc.initWithContentsOfFile(path);
  img.drawInRectFromRectOperationFraction($.NSMakeRect(0, 0, SIZE, SIZE), $.NSZeroRect, $.NSCompositingOperationSourceOver, 1);
}

function fontAttrs(size, c) {
  return $.NSDictionary.dictionaryWithObjectsForKeys(
    $([$.NSFont.systemFontOfSizeWeight(size, 0.4), color(c)]),
    $([$.NSFontAttributeName, $.NSForegroundColorAttributeName]));
}

// Draws text centered on (cx, cy), shrinking it to fit maxW, and shortening it if it still won't fit.
function centeredText(s, size, minSize, maxW, cx, cy, c) {
  let str = s, attrs = fontAttrs(size, c), w = $.NSString.stringWithString(str).sizeWithAttributes(attrs).width;
  if (w > maxW) { size = Math.max(minSize, size * maxW / w); attrs = fontAttrs(size, c); }
  while ($.NSString.stringWithString(str).sizeWithAttributes(attrs).width > maxW && str.length > 2) {
    str = str.slice(0, str.endsWith('…') ? -2 : -1) + '…';
  }
  const ns = $.NSString.stringWithString(str), sz = ns.sizeWithAttributes(attrs);
  const font = $.NSFont.systemFontOfSizeWeight(size, 0.4);
  // Center on the capital letters, not the whole line box: the baseline sits
  // half a cap height below the center, and the drawing point is one descender below that.
  const y = cy - font.capHeight / 2 + font.descender;
  ns.drawAtPointWithAttributes($.NSMakePoint(cx - sz.width / 2, y), attrs);
}

function roundRect(r, radius) { return $.NSBezierPath.bezierPathWithRoundedRectXRadiusYRadius(r, radius, radius); }

// Recolor: replace Claude's orange with one flat color and keep the off-white mark.
function recolor(inp, out, T) {
  const rep0 = $.NSBitmapImageRep.imageRepWithData($.NSData.dataWithContentsOfFile(inp));
  const w = rep0.pixelsWide, h = rep0.pixelsHigh;
  const spots = [[0.16, 0.5], [0.5, 0.16], [0.78, 0.78], [0.23, 0.78]].map(([x, y]) => {
    const c = rep0.colorAtXY(Math.round(x * w), Math.round(y * h));
    return [c.redComponent, c.greenComponent, c.blueComponent].map(v => Math.round(v * 255));
  });
  spots.sort((a, b) => (b[0] - b[2]) - (a[0] - a[2]));
  const bg = spots[1], d = lin(bg[0]) - lin(bg[2]);
  if (d < 0.25) throw new Error('Claude icon is not the expected orange');
  const k = 0.3, k2 = 0.7, q = 1 / (d * (k2 - k)), bias = (1 - k) / (k2 - k);
  const V = (x, y, z, ww) => $.CIVector.vectorWithXYZW(x, y, z, ww);
  const img = $.CIImage.imageWithContentsOfURL($.NSURL.fileURLWithPath(inp)), ext = img.extent;
  const m = $.CIFilter.filterWithName('CIColorMatrix'); const tv = V(-q, 0, q, 0);
  m.setValueForKey(img, 'inputImage');
  m.setValueForKey(tv, 'inputRVector'); m.setValueForKey(tv, 'inputGVector'); m.setValueForKey(tv, 'inputBVector');
  m.setValueForKey(V(0, 0, 0, 0), 'inputAVector'); m.setValueForKey(V(bias, bias, bias, 1), 'inputBiasVector');
  const cl = $.CIFilter.filterWithName('CIColorClamp'); cl.setValueForKey(m.outputImage, 'inputImage');
  const mark = $.CIImage.imageWithColor($.CIColor.colorWithRedGreenBlue(254 / 255, 252 / 255, 251 / 255)).imageByCroppingToRect(ext);
  const solid = $.CIImage.imageWithColor($.CIColor.colorWithRedGreenBlue(T[0] / 255, T[1] / 255, T[2] / 255)).imageByCroppingToRect(ext);
  const b = $.CIFilter.filterWithName('CIBlendWithMask');
  b.setValueForKey(mark, 'inputImage'); b.setValueForKey(solid, 'inputBackgroundImage'); b.setValueForKey(cl.outputImage, 'inputMaskImage');
  const cut = $.CIFilter.filterWithName('CIBlendWithAlphaMask');
  cut.setValueForKey(b.outputImage, 'inputImage');
  cut.setValueForKey($.CIImage.emptyImage.imageByCroppingToRect(ext), 'inputBackgroundImage');
  cut.setValueForKey(img, 'inputMaskImage');
  save($.NSBitmapImageRep.alloc.initWithCIImage(cut.outputImage.imageByCroppingToRect(ext)), out);
}

// The ribbon sits at the bottom, a little wider than the icon. Its ends fold up and tuck in behind it.
const RIB = { x0: 34, x1: 990, y0: 74, y1: 306, fold: 66 };
const shade = (c, f) => c.map(v => Math.round(v * f));
function polygon(pts) {
  const p = $.NSBezierPath.bezierPath;
  pts.forEach(([x, y], i) => i ? p.lineToPoint($.NSMakePoint(x, y)) : p.moveToPoint($.NSMakePoint(x, y)));
  p.closePath; return p;
}
function ribbonFolds(c) { // drawn before the icon, so the icon covers the tucked-in part
  color(shade(c, 0.55)).setFill;
  polygon([[RIB.x0, RIB.y1 - 1], [260, RIB.y1 - 1], [260, RIB.y1 + RIB.fold], [RIB.x0 + 66, RIB.y1 + RIB.fold]]).fill;
  polygon([[RIB.x1, RIB.y1 - 1], [764, RIB.y1 - 1], [764, RIB.y1 + RIB.fold], [RIB.x1 - 66, RIB.y1 + RIB.fold]]).fill;
}
function ribbonFront(c) {
  $.NSGraphicsContext.saveGraphicsState;
  const sh = $.NSShadow.alloc.init;
  sh.shadowColor = $.NSColor.colorWithSRGBRedGreenBlueAlpha(0, 0, 0, 0.35);
  sh.shadowBlurRadius = 18; sh.shadowOffset = $.NSMakeSize(0, -6); sh.set;
  color(c).setFill;
  $.NSBezierPath.fillRect($.NSMakeRect(RIB.x0, RIB.y0, RIB.x1 - RIB.x0, RIB.y1 - RIB.y0));
  $.NSGraphicsContext.restoreGraphicsState;
}
// Corner: a letter tile over the bottom right, with a white border.
function cornerTile(c, onC, label) {
  const s = 390, x = 960 - s, y = 64, b = 34;
  color(WHITE).setFill;
  roundRect($.NSMakeRect(x - b, y - b, s + 2 * b, s + 2 * b), 96 + b).fill;
  color(c).setFill; roundRect($.NSMakeRect(x, y, s, s), 96).fill;
  centeredText((label || '?').substr(0, 1).toUpperCase(), 300, 300, 360, x + s / 2, y + s / 2, onC);
}
function run(argv) {
  const [inp, out, style, hex, label] = argv;
  const C = rgb(hex), onC = lum(C) > 165 ? INK : WHITE;
  if (style === 'recolor') { recolor(inp, out, C); return 'ok'; }
  const rep = canvas(() => {
    if (style === 'letter') {
      const sh = $.NSShadow.alloc.init;
      sh.shadowColor = $.NSColor.colorWithSRGBRedGreenBlueAlpha(0, 0, 0, 0.3);
      sh.shadowBlurRadius = 24; sh.shadowOffset = $.NSMakeSize(0, -10); sh.set;
      color(C).setFill; roundRect(sq(), RADIUS).fill;
      $.NSShadow.alloc.init.set;
      centeredText((label || '?').substr(0, 1).toUpperCase(), 560, 560, 700, 512, 512, onC);
      return;
    }
    if (style === 'label') ribbonFolds(C);
    drawBase(inp);
    if (style === 'outline') {
      const p = roundRect($.NSInsetRect(sq(), -30, -30), RADIUS + 30);
      p.lineWidth = 40; color(C).setStroke; p.stroke;
    } else if (style === 'dot') {
      color(WHITE).setFill; $.NSBezierPath.bezierPathWithOvalInRect($.NSMakeRect(838 - 135, 186 - 135, 270, 270)).fill;
      color(C).setFill; $.NSBezierPath.bezierPathWithOvalInRect($.NSMakeRect(838 - 110, 186 - 110, 220, 220)).fill;
    } else if (style === 'label') {
      ribbonFront(C);
      centeredText(label, 205, 120, 830, 512, (RIB.y0 + RIB.y1) / 2, onC);
    } else if (style === 'corner') {
      cornerTile(C, onC, label);
    } else {
      throw new Error('unknown style ' + style);
    }
  });
  save(rep, out);
  return 'ok';
}
JS
}

make_icon() { # make_icon STYLE HEX LABEL OUT.icns
  local style=$1 hex=$2 label=$3 out=$4 tmp s
  if [ "$style" = plain ]; then cp "$CLAUDE_ICNS" "$out"; return; fi
  tmp="$WORK/icon-$RANDOM$RANDOM"; mkdir -p "$tmp/out.iconset"
  osascript -l JavaScript "$WORK/icon.js" "$BASE_PNG" "$tmp/1024.png" "$style" "$hex" "$label" || return 1
  for s in 16 32 128 256 512; do
    sips -z $s $s "$tmp/1024.png" --out "$tmp/out.iconset/icon_${s}x${s}.png" >/dev/null || return 1
    sips -z $((s * 2)) $((s * 2)) "$tmp/1024.png" --out "$tmp/out.iconset/icon_${s}x${s}@2x.png" >/dev/null || return 1
  done
  iconutil -c icns "$tmp/out.iconset" -o "$out"
}

build_app() { # build_app NAME DATA STYLE HEX SLUG
  local name=$1 data=$2 style=$3 hex=$4 slug=$5 app="$DEST/Claude - $1.app" esc_bin esc_data
  rm -rf "$app"
  mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" || return 1
  make_icon "$style" "$hex" "$name" "$app/Contents/Resources/AppIcon.icns" || cp "$CLAUDE_ICNS" "$app/Contents/Resources/AppIcon.icns"
  cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>$(xml "Claude - $name")</string>
  <key>CFBundleDisplayName</key><string>$(xml "Claude - $name")</string>
  <key>CFBundleIdentifier</key><string>$ID_PREFIX.$slug</string>
  <key>CFBundleExecutable</key><string>launcher</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>ClaudeProfileDataDir</key><string>$(xml "$data")</string>
  <key>ClaudeProfileIconStyle</key><string>$style</string>
  <key>ClaudeProfileColor</key><string>$hex</string>
</dict></plist>
EOF
  printf -v esc_bin '%q' "$CLAUDE_BIN"
  printf -v esc_data '%q' "--user-data-dir=$data"
  cat > "$app/Contents/MacOS/launcher" <<EOF
#!/bin/bash
# Claude - $name: starts Claude with its own data folder. Made by $APP_TITLE $VERSION.
exec $esc_bin $esc_data "\$@"
EOF
  chmod +x "$app/Contents/MacOS/launcher"
  codesign --force --sign - "$app" >/dev/null 2>&1 || true
  # Newer macOS shrinks app icons that aren't a plain rounded square onto a gray tile. An icon
  # attached the way Finder's Get Info does it is shown as drawn. This has to come after signing.
  osascript -l JavaScript -e 'ObjC.import("AppKit"); function run(a) { $.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile(a[0] + "/Contents/Resources/AppIcon.icns"), a[0], 0); }' "$app" >/dev/null 2>&1 || true
  touch "$app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" >/dev/null 2>&1 || true
}

# ── Questions ───────────────────────────────────────────────────────────────
# Answers are kept by profile number, so going back shows what was picked before.
P_NAME=(); P_GIVEN=(); P_DATA=(); P_STYLE=(); P_COLOR=(); P_SLUG=()
p=0   # the profile being set up. Names, folders and colors only have to differ from earlier ones.

name_taken() { local n i; n="$(lower "$1")"; for ((i = 0; i < p; i++)); do [ "$(lower "${P_NAME[$i]}")" = "$n" ] && return 0; done; return 1; }
data_taken() { local i; for ((i = 0; i < p; i++)); do [ "${P_DATA[$i]}" = "$1" ] && return 0; done; return 1; }
slug_taken() { local i; for ((i = 0; i < p; i++)); do [ "${P_SLUG[$i]}" = "$1" ] && return 0; done; return 1; }
color_taken() { local i; for ((i = 0; i < p; i++)); do [ "${P_COLOR[$i]}" = "$1" ] && return 0; done; return 1; }

ask_name() { # ask_name "suggested"  → sets NAME
  local suggest=$1 opts=() o i
  for o in "$suggest" Personal Work; do
    [ -z "$o" ] && continue
    name_taken "$o" && continue
    case " ${opts[*]+${opts[*]}} " in *" $o "*) continue ;; esac
    opts+=("$o")
  done
  say "What should this one be called?"
  for i in ${opts[@]+"${!opts[@]}"}; do
    printf '    %s%d%s  Claude - %s\n' "$C_ACC" $((i + 1)) "$RESET" "${opts[$i]}"
  done
  printf '    %s%d%s  Something else\n' "$C_ACC" $((${#opts[@]} + 1)) "$RESET"
  while :; do
    if [ ${#opts[@]} -gt 0 ]; then ask "Pick a number, or just type a name:" "1" || return 1; else ask "Type a name:" "" || return 1; fi
    NAME=$REPLY
    if [[ "$NAME" =~ ^[0-9]+$ ]]; then
      if [ "$NAME" -ge 1 ] && [ "$NAME" -le ${#opts[@]} ]; then NAME=${opts[$((NAME - 1))]}
      elif [ "$NAME" -eq $((${#opts[@]} + 1)) ]; then ask "Type a name:" "" || continue; NAME=$REPLY
      else warn "That isn't one of the choices."; continue; fi
    fi
    NAME="$(printf '%s' "$NAME" | sed -E 's/^[Cc]laude *- *//')"
    if [ -z "$NAME" ]; then warn "The name can't be empty."; continue; fi
    case "$NAME" in */*|*:*) warn "Names can't contain / or :"; continue ;; esac
    if name_taken "$NAME"; then warn "You already have a profile called that."; continue; fi
    break
  done
  return 0
}

ask_style() { # ask_style default-index → sets STYLE
  local def=$1 i
  say "How should its icon stand out in the Dock?"
  for i in "${!STY_ID[@]}"; do
    printf '    %s%d%s  %-10s %s%s%s\n' "$C_ACC" $((i + 1)) "$RESET" "${STY_NAME[$i]}" "$C_MUTED" "${STY_DESC[$i]}" "$RESET"
  done
  while :; do
    ask "Style:" "$((def + 1))" || return 1
    if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le ${#STY_ID[@]} ]; then STYLE=${STY_ID[$((REPLY - 1))]}; break; fi
    warn "Pick a number from 1 to ${#STY_ID[@]}."
  done
  return 0
}

show_palette() {
  local i n=${#PAL_NAME[@]} half col
  half=$(( (n + 1) / 2 ))
  for ((i = 0; i < half; i++)); do
    col="$(printf '    %s%2d%s %s %-12s' "$C_ACC" $((i + 1)) "$RESET" "$(swatch "${PAL_HEX[$i]}")" "${PAL_NAME[$i]}")"
    if [ $((i + half)) -lt "$n" ]; then
      col="$col$(printf '  %s%2d%s %s %s' "$C_ACC" $((i + half + 1)) "$RESET" "$(swatch "${PAL_HEX[$((i + half))]}")" "${PAL_NAME[$((i + half))]}")"
    fi
    printf '%s\n' "$col"
  done
  note "    …or type any color as a hex code, like #C3A778"
}

ask_color() { # ask_color DEFAULT-ANSWER STYLE → sets COLOR (hex)
  local def=$1 style=$2 h r g b
  say "Pick its color:"
  show_palette
  while :; do
    ask "Color:" "$def" || return 1
    h="$(printf '%s' "$REPLY" | tr -d '# ' | tr '[:lower:]' '[:upper:]')"
    if [[ "$h" =~ ^[0-9]+$ ]] && [ "$h" -ge 1 ] && [ "$h" -le ${#PAL_HEX[@]} ]; then COLOR=${PAL_HEX[$((h - 1))]}
    elif [[ "$h" =~ ^[0-9A-F]{3}$ ]]; then COLOR="${h:0:1}${h:0:1}${h:1:1}${h:1:1}${h:2:1}${h:2:1}"
    elif [[ "$h" =~ ^[0-9A-F]{6}$ ]]; then COLOR=$h
    else warn "Pick a number from the list, or a hex code like #C3A778."; continue; fi
    if [ "$style" = recolor ]; then
      r=$((16#${COLOR:0:2})); g=$((16#${COLOR:2:2})); b=$((16#${COLOR:4:2}))
      if [ $(( (2126 * r + 7152 * g + 722 * b) / 10000 )) -gt 205 ]; then
        warn "That color is very light, so Claude's white mark will be hard to see on it."
        yes_no "Use it anyway?" n || continue
      fi
    fi
    break
  done
  return 0
}

default_color() { # the color picked before, or the first one no earlier profile uses
  local i had=${P_COLOR[$p]:-none}
  if [ "$had" != none ]; then
    for i in "${!PAL_HEX[@]}"; do [ "${PAL_HEX[$i]}" = "$had" ] && { echo $((i + 1)); return; }; done
    echo "#$had"; return
  fi
  for i in "${!PAL_HEX[@]}"; do color_taken "${PAL_HEX[$i]}" || { echo $((i + 1)); return; }; done
  echo 1
}

clean_path() { # drag-and-drop gives "/path/with\ spaces " → /path/with spaces
  local p=$1
  p="$(printf '%s' "$p" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e "s/^['\"]//" -e "s/['\"]\$//" -e 's/\\\(.\)/\1/g')"
  case "$p" in "~"*) p="$HOME${p#\~}" ;; esac
  p="${p%/}"
  printf '%s' "$p"
}

preview() { # preview NAME STYLE COLOR DATA
  local i FOUND=""; i=$(style_index "$2")
  [ $p -gt 0 ] && [ -d "$4" ] && FOUND=" ${C_MUTED}(already there, will be used)${RESET}"
  if [ "$PIN" = 1 ]; then HEAD="$STEP · $1 is ready"; pin_body; else echo; fi
  wiz_cheer "$(shown_hex "$2" "$3")" \
    "${BOLD}Claude - $1${RESET}" \
    "$(printf '%sicon:%s %s' "$C_MUTED" "$RESET" "${STY_NAME[$i]}$([ "$2" != plain ] && printf ', #%s' "$3")")" \
    "$(printf '%sdata:%s %s' "$C_MUTED" "$RESET" "$(tilde "$4")")$FOUND"
}

# ── Start ───────────────────────────────────────────────────────────────────
clear 2>/dev/null || true
pin_begin
keys_begin
[ "$PIN" = 0 ] && echo
wiz_intro
if [ "$PIN" = 1 ]; then CROWD=(4A90C9 C3A778 7B3F6E); page "Step 1 of 4 · How many profiles?"; else echo; fi
printf '  %s%s%s %sv%s%s\n' "$BOLD" "$APP_TITLE" "$RESET" "$C_MUTED" "$VERSION" "$RESET"
say "Run several Claude accounts side by side, each with its own name,"
say "color and Dock icon."
[ "$PIN" = 0 ] && echo
note "Each profile is a small app that opens your installed Claude with its"
note "own data folder, so logins and chats stay apart. Claude itself is not"
note "copied or changed, and it keeps updating as usual."
note "Not made by or affiliated with Anthropic."

[ "$(uname)" = Darwin ] || fail "This only works on a Mac."
CLAUDE_APP_PATH="$(find_claude)"
[ -n "$CLAUDE_APP_PATH" ] || fail "Couldn't find Claude. Install it from claude.ai/download, then run this again."
CLAUDE_EXEC_NAME="$(defaults read "$CLAUDE_APP_PATH/Contents/Info" CFBundleExecutable 2>/dev/null || echo Claude)"
CLAUDE_BIN="$CLAUDE_APP_PATH/Contents/MacOS/$CLAUDE_EXEC_NAME"
[ -x "$CLAUDE_BIN" ] || fail "Found $CLAUDE_APP_PATH, but it looks incomplete. Reinstall Claude and try again."
ICON_NAME="$(defaults read "$CLAUDE_APP_PATH/Contents/Info" CFBundleIconFile 2>/dev/null || echo electron)"
CLAUDE_ICNS="$CLAUDE_APP_PATH/Contents/Resources/${ICON_NAME%.icns}.icns"
[ -f "$CLAUDE_ICNS" ] || fail "Couldn't find Claude's icon inside $CLAUDE_APP_PATH."
[ "$PIN" = 0 ] && echo
ok "Found Claude at $(tilde "$CLAUDE_APP_PATH")"

WORK="$(mktemp -d -t claude-profiles)"
iconutil -c iconset "$CLAUDE_ICNS" -o "$WORK/orig.iconset" 2>/dev/null || fail "Couldn't read Claude's icon."
BASE_PNG="$WORK/orig.iconset/icon_512x512@2x.png"
if [ ! -f "$BASE_PNG" ]; then
  BASE_PNG="$WORK/base1024.png"
  sips -z 1024 1024 "$(ls "$WORK"/orig.iconset/*.png | tail -1)" --out "$BASE_PNG" >/dev/null 2>&1 || fail "Couldn't read Claude's icon."
fi
write_painter

ask_folder() { # sets GIVEN to an existing data folder, or "" to make a new one
  local had=${P_GIVEN[$p]:-} def=n
  [ -n "$had" ] && def=y
  while :; do
    page "$STEP · Data folder" "Profile $((p + 1)) of $COUNT"
    yes_no "Do you already have a data folder for this account?" $def
    case $? in 1) GIVEN=""; return 0 ;; 2) return 1 ;; esac
    note "Drag the folder into this window, or type its path."
    note "These usually live in ~/Library/Application Support"
    while :; do
      ask "Folder:" "$had" || continue 2
      if [ "$REPLY" = "$had" ]; then GIVEN=$had; else GIVEN="$(clean_path "$REPLY")"; fi
      if [ -z "$GIVEN" ]; then warn "Give a folder, or press Esc to go back."; continue; fi
      if [ ! -d "$GIVEN" ]; then warn "There's no folder at $(tilde "$GIVEN")."; continue; fi
      if [ "$GIVEN" = "$DEFAULT_DATA" ]; then warn "That's your main Claude folder, already used by profile 1."; continue; fi
      if data_taken "$GIVEN"; then warn "Another profile already uses that folder."; continue; fi
      if [ ! -d "$GIVEN/Local Storage" ] && [ ! -f "$GIVEN/config.json" ] && [ ! -f "$GIVEN/Preferences" ]; then
        warn "That folder doesn't look like Claude data."
        yes_no "Use it anyway?" n || continue
      fi
      return 0
    done
  done
}

finish_profile() { # works out the data folder and app ID, then shows the result
  local name=${P_NAME[$p]} data=${P_GIVEN[$p]:-} short slug n=2
  if [ $p -eq 0 ]; then data=$DEFAULT_DATA; fi
  if [ -z "$data" ]; then
    short="$(printf '%s' "$name" | tr -cd 'A-Za-z0-9_-')"
    [ -z "$short" ] && short="Profile$((p + 1))"
    data="$SUPPORT/Claude-$short"
    while data_taken "$data" || [ "$data" = "$DEFAULT_DATA" ]; do data="$SUPPORT/Claude-$short$n"; n=$((n + 1)); done
  fi
  slug="$(lower "$name" | tr -cs 'a-z0-9' '-' | sed -e 's/^-//' -e 's/-$//')"
  [ $p -eq 0 ] && slug="main"
  [ -z "$slug" ] && slug="profile$((p + 1))"
  while slug_taken "$slug"; do slug="$slug-$p"; done
  P_DATA[$p]=$data; P_SLUG[$p]=$slug
  preview "$name" "${P_STYLE[$p]}" "$(shown_hex "${P_STYLE[$p]}" "${P_COLOR[$p]}")" "$data"
}

confirm() { # returns 1 to go back
  local i s d names=()
  crowd "$COUNT"
  page "Step 3 of 4 · Ready to make these?" "Ready to make these"
  for ((i = 0; i < COUNT; i++)); do
    s=$(style_index "${P_STYLE[$i]}")
    d=${P_DATA[$i]}; case "$d" in "$SUPPORT/"*) d="…/${d#"$SUPPORT/"}" ;; *) d="$(tilde "$d")" ;; esac   # short enough for one line
    printf '    %s  %s%-24s%s %-10s %s%s%s\n' "$(swatch "$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")")" \
      "$BOLD" "Claude - ${P_NAME[$i]}" "$RESET" "${STY_NAME[$s]}" "$C_MUTED" "$d" "$RESET"
    [ -e "$DEST/Claude - ${P_NAME[$i]}.app" ] && names+=("Claude - ${P_NAME[$i]}")
  done
  echo
  note "They'll go in $(tilde "$DEST")"
  if [ ${#names[@]} -gt 0 ]; then
    warn "Already there, will be replaced: $(printf '%s, ' "${names[@]}" | sed 's/, $//')"
    note "  (Only the small app is replaced. Its data folder isn't touched.)"
  fi
  echo
  yes_no "Make them now?" y
  case $? in 1) echo; say "No problem, nothing was changed."; echo; exit 0 ;; 2) return 1 ;; esac
  return 0
}

# ── The questions, one screen at a time. Esc goes to the screen before. ─────
last_screen() { if [ "${P_STYLE[$p]}" = plain ]; then SCREEN=style; else SCREEN=color; fi; }
leave_profile() { # back past the first question of a profile
  if [ $p -eq 0 ]; then SCREEN=count; else wiz_leave; p=$((p - 1)); last_screen; fi
}
next_profile() {
  if [ $p -ge "$COUNT" ]; then SCREEN=confirm; return; fi
  if [ $p -eq 0 ]; then SCREEN=name; else SCREEN=folder; fi
  crowd $p; wiz_arrive
}

COUNT=2; SCREEN=count; FIRST=1
while [ "$SCREEN" != build ]; do
  STEP="Step 2 of 4 · Profile $((p + 1)) of $COUNT"
  case $SCREEN in count) CAN_BACK=0 ;; confirm) CAN_BACK=1 ;; *) CAN_BACK=1; crowd $p ;; esac
  case $SCREEN in
    count)
      if [ $FIRST = 1 ] && [ "$PIN" = 1 ]; then echo
      else CROWD=(4A90C9 C3A778 7B3F6E); page "Step 1 of 4 · How many profiles?" "How many profiles?"; fi
      FIRST=0
      note "One per Claude account. The first one keeps your current Claude data."
      while :; do
        ask "Number of profiles:" "$COUNT"
        if [[ "$REPLY" =~ ^[0-9]+$ ]] && [ "$REPLY" -ge 1 ] && [ "$REPLY" -le 10 ]; then COUNT=$REPLY; break; fi
        warn "Pick a number from 1 to 10."
      done
      p=0; next_profile ;;
    folder)
      if ask_folder; then P_GIVEN[$p]=$GIVEN; SCREEN=name; else leave_profile; fi ;;
    name)
      SUGGEST=${P_NAME[$p]:-}
      if [ $p -eq 0 ]; then
        page "$STEP · Name your main Claude" "Profile 1 of $COUNT · your main Claude"
        note "This one uses the account you're already signed in to, from your usual"
        note "data folder: $(tilde "$DEFAULT_DATA")"
        echo
        [ -z "$SUGGEST" ] && SUGGEST=Personal
      else
        page "$STEP · Name" ""
        [ -z "$SUGGEST" ] && [ -n "${P_GIVEN[$p]:-}" ] && SUGGEST="$(basename "${P_GIVEN[$p]}" | sed -E 's/^[Cc]laude[- _]*//')"
      fi
      if ask_name "$SUGGEST"; then P_NAME[$p]=$NAME; SCREEN=style
      elif [ $p -eq 0 ]; then leave_profile
      else SCREEN=folder; fi ;;
    style)
      page "$STEP · ${P_NAME[$p]} · Icon style" ""
      if ! ask_style "$(style_index "${P_STYLE[$p]:-outline}")"; then SCREEN=name; continue; fi
      P_STYLE[$p]=$STYLE
      if [ "$STYLE" = plain ]; then P_COLOR[$p]=none; finish_profile; p=$((p + 1)); next_profile
      else SCREEN=color; fi ;;
    color)
      page "$STEP · ${P_NAME[$p]} · Color" ""
      if ! ask_color "$(default_color)" "${P_STYLE[$p]}"; then SCREEN=style; continue; fi
      P_COLOR[$p]=$COLOR; finish_profile; p=$((p + 1)); next_profile ;;
    confirm)
      if confirm; then SCREEN=build; else p=$((COUNT - 1)); last_screen; fi ;;
  esac
done
CAN_BACK=0

# ── Build ───────────────────────────────────────────────────────────────────
page "Step 4 of 4 · Making your profiles" "Making your profiles"
mkdir -p "$DEST" || fail "Couldn't create $(tilde "$DEST")."
FAILED=0
for ((i = 0; i < COUNT; i++)); do
  crowd $i "$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")"
  cast "Claude - ${P_NAME[$i]}" "$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")" build_app "${P_NAME[$i]}" "${P_DATA[$i]}" "${P_STYLE[$i]}" "${P_COLOR[$i]}" "${P_SLUG[$i]}" || FAILED=$((FAILED + 1))
done
crowd "$COUNT"
[ $FAILED -gt 0 ] && fail "$FAILED profile(s) couldn't be made. Check that you can write to $(tilde "$DEST")."

[ -z "${NO_OPEN:-}" ] && open "$DEST"

# ── Done ────────────────────────────────────────────────────────────────────
HEXES=()
for ((i = 0; i < COUNT; i++)); do HEXES+=("$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")"); done
if [ "$PIN" = 1 ]; then page "All set! Your profiles are ready"; fi
fireworks "${HEXES[@]}"

bar() { printf '  %s│%s%s\n' "$C_ACC" "$RESET" "${1:-}"; }
if [ "$PIN" = 1 ]; then crowd "$COUNT"; pin_draw; else echo; fi
printf '  %s╭──────────────────────────────────────────────────────────%s\n' "$C_ACC" "$RESET"
[ "$PIN" = 0 ] && bar
# A wizard for every profile, five to a row (when they aren't already pinned up top).
EYES='^'
ROW=()
for ((i = 0; PIN == 0 && i < COUNT; i++)); do
  ROW+=("${HEXES[$i]}")
  if [ ${#ROW[@]} -eq 5 ] || [ $i -eq $((COUNT - 1)) ]; then
    wiz_row 0 "${ROW[@]}" | while IFS= read -r line; do bar "  $line"; done
    ROW=()
  fi
done
[ "$PIN" = 0 ] && bar
bar "  ${BOLD}${C_OK}All set!${RESET} $COUNT profile$([ "$COUNT" -gt 1 ] && echo s) ready in a Finder window."
[ "$PIN" = 0 ] && bar
# Pinned: leave the list out if the window is too short for it.
for ((i = 0; (PIN == 0 || ROWS - PIN_H >= COUNT + 14) && i < COUNT; i++)); do
  bar "    $(swatch "$(shown_hex "${P_STYLE[$i]}" "${P_COLOR[$i]}")")  ${BOLD}Claude - ${P_NAME[$i]}${RESET}"
done
[ "$PIN" = 0 ] && bar
bar "  ${BOLD}Next${RESET}"
bar "  1. Quit Claude if it is open."
bar "  2. Drag each profile from the Finder window to your Dock."
bar "     You can remove the regular Claude icon from the Dock."
bar "  3. Open a new profile and sign in. ${BOLD}Tip:${RESET} use a private browser"
bar "     window so it signs in to the right account."
bar
bar "  ${C_MUTED}When Claude updates, quit all profiles, then reopen them from${RESET}"
bar "  ${C_MUTED}their icons. Run this again any time to add or change one.${RESET}"
[ "$PIN" = 0 ] && bar
printf '  %s╰──────────────────────────────────────────────────────────%s\n' "$C_ACC" "$RESET"
echo
