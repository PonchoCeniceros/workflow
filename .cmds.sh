# Si WezTerm se abrio desde un Atajo de Apple, hereda el TMPDIR del helper de
# Shortcuts: una ruta tan larga que los sockets de Neovim ya no caben en el
# limite de 104 caracteres de macOS, y fzf-lua falla en serverstart()
if [[ "$TMPDIR" == *com.apple.shortcuts* ]]; then
  export TMPDIR="$(getconf DARWIN_USER_TEMP_DIR)"
fi

# -------------------------------------------------------------------
# Bienvenida al abrir la terminal (omitida dentro de una terminal de Neovim)
# En WezTerm el avatar es una imagen (wezterm imgcat); en cualquier otra
# terminal cae al avatar ascii de https://blobatar.dev/
# -------------------------------------------------------------------

_wf_dir="${${(%):-%x}:A:h}"
_wf_avatar_img="$_wf_dir/.assets/profiles/blobatar_term.png"

# Cuantas celdas ocupa un caracter braille: depende del font fallback de la
# terminal (JetBrains Mono no trae braille y el fallback suele ser doble ancho).
# Se mide preguntandole a la terminal la posicion del cursor.
_wf_braille_cells() {
  local resp col
  if [ -n "$WF_AVATAR_CELLS" ]; then
    print -r -- "$WF_AVATAR_CELLS"
    return
  fi
  if [[ ! -t 1 ]]; then
    print -r -- 1
    return
  fi
  printf '\r⠿\033[6n' >/dev/tty
  if ! IFS= read -rs -d R -t 0.3 resp </dev/tty 2>/dev/null; then
    printf '\r    \r' >/dev/tty
    print -r -- 1
    return
  fi
  printf '\r    \r' >/dev/tty
  col="${resp##*;}"
  if [[ "$col" == <-> ]] && (( col >= 3 )); then
    print -r -- 2
  else
    print -r -- 1
  fi
}

_wf_welcome() {
  local cells aw gap=4 use_img=0
  if [[ "$TERM_PROGRAM" == WezTerm && -z "$TMUX" && -t 1 && -f "$_wf_avatar_img" ]] && (( $+commands[wezterm] )); then
    use_img=1
    aw=10
  else
    cells="$(_wf_braille_cells)"
    aw=$((10 * cells))
  fi

  # la interfaz usa la paleta ansi (0-15) para que la remapee cada tema;
  # el avatar va en truecolor porque es su color propio, no del tema
  local cream=$'\033[38;2;213;216;198m' # D5D8C6
  local accent=$'\033[38;5;3m'  # amarillo
  local dim=$'\033[38;5;8m'     # gris (negro brillante)
  local val=$'\033[39m'         # foreground por defecto
  local bold=$'\033[1m'
  local rst=$'\033[0m'
  local bar="${accent}▎${rst}"

  local -a avatar lines
  avatar=(
    '⠀⢀⣴⣾⣿⣿⣿⣶⣄⠀'
    '⢠⣿⠿⣿⣿⣿⠿⣿⣿⣆'
    '⣿⣿⣀⣿⣿⣿⣀⣿⣿⣿'
    '⠹⣿⣿⣿⣿⣿⣿⣿⣿⠏'
    '⠀⠈⠻⢿⣿⣿⣿⠿⠋⠀'
  )

  local name
  name="$(git config --global user.name 2>/dev/null)"
  name="${name%% *}"
  [ -n "$name" ] || name="$USER"

  lines=(
    "${bar} ${bold}Welcome back, ${name}!${rst}"
    "${bar} ${dim}host   ${rst}${val}${HOST%%.*}${rst}"
    "${bar} ${dim}os     ${rst}${val}macOS $(sw_vers -productVersion 2>/dev/null)${rst}"
    "${bar} ${dim}shell  ${rst}${val}zsh ${ZSH_VERSION}${rst}"
    "${bar} ${dim}dir    ${rst}${val}${PWD/#$HOME/~}${rst}"
  )

  # las dos columnas tienen distinto alto: cada una se centra verticalmente
  local i j k n ao io
  n=${#avatar[@]}
  (( ${#lines[@]} > n )) && n=${#lines[@]}
  ao=$(((n - ${#avatar[@]}) / 2))
  io=$(((n - ${#lines[@]}) / 2))

  if (( use_img )); then
    echo
    for k in {1..${#lines[@]}}; do
      printf '\r\033[%dC%s\n' $((2 + aw + gap)) "${lines[$k]}"
    done
    printf '\r\033[%dA\033[2C' ${#lines[@]}
    if wezterm imgcat --no-move-cursor --width $aw --height ${#lines[@]} "$_wf_avatar_img" 2>/dev/null; then
      printf '\r\033[%dB\n' ${#lines[@]}
      return
    fi
    printf '\r\033[A\033[J'
    aw=$((10 * $(_wf_braille_cells)))
  fi

  echo
  for i in {1..$n}; do
    # zsh indexa desde 1 y los negativos cuentan desde el final: hay que acotar
    j=$((i - ao)); k=$((i - io))
    if (( j >= 1 && j <= ${#avatar[@]} )); then
      printf '  %s%s%s' "$cream" "${avatar[$j]}" "$rst"
    else
      printf '  %*s' $aw ""
    fi
    if (( k >= 1 && k <= ${#lines[@]} )); then
      printf '%*s%s' $gap "" "${lines[$k]}"
    fi
    printf '\n'
  done
  echo
}

# Se difiere al primer prompt en vez de correrla aqui: durante el sourcing
# del .zshrc, Powerlevel10k todavia se esta inicializando y sus consultas a
# la terminal se cruzan con las de 'wezterm imgcat', que entonces falla y
# deja sus respuestas sueltas en la linea de comandos
if [ -z "$NVIM" ]; then
  autoload -Uz add-zsh-hook
  _wf_welcome_once() {
    add-zsh-hook -d precmd _wf_welcome_once
    # se consulta aqui y no al registrar el hook: install.sh agrega el export
    # al final del .zshrc, despues de la linea que lee este archivo
    [ "$WORKFLOW_BANNER" = "0" ] && return
    _wf_welcome
  }
  add-zsh-hook precmd _wf_welcome_once
fi

# -------------------------------------------------------------------
# Comandos generales
#
# 'gtnv' (Go To Neovim) Dirigirme a la configuracion de mi IDE Lazyvim
# 'gtoc' (Go To Opencode) Dirigirme a la configuracion de Opencode
# 'cls' (Clear screen) Limpiar el buffer de la session actual
# 'gtz' (Go To .zshrc) Acceder a la configuracion en .zshrc
# 'srcz' (Source .zshrc) Guardar la configuracion en .zshrc
# 'ot' (Open Tab) Abrir un nuevo tab en el mismo directorio
# 'opwl' (Open Wallet) Abrir el archivo de credenciales de uso cotidiano
# -------------------------------------------------------------------
alias gtnv="cd ~/.config/nvim"
alias gtoc="cd ~/.config/opencode"
alias cls="clear"
alias q="exit"
alias gtz="nv ~/.zshrc"
srcz() {
  cd ~ && source .zshrc
}

ot() {
  wezterm cli spawn --cwd "$(pwd)" >/dev/null 2>&1
}

opwl() {
  local keys_file="$HOME/workflow/.wallet/keys.csv"
  nv "$keys_file"
}

# -------------------------------------------------------------------
# Helper: selector de tema con fzf
# -------------------------------------------------------------------
# Temas disponibles, del mas claro al mas oscuro
_themes() {
  print -l dawn frappe macchiato moon dracula mocha pine carbon
}

# Todas las llaves que _wezscheme sabe traducir, no solo las del menu:
# el default de WezTerm puede ser cualquiera de estas
_allkeys() {
  print -l catppuccin-mocha catppuccin-macchiato catppuccin-frappe catppuccin-latte \
    rose-pine rose-pine-moon rose-pine-dawn onedark onedark_dark carbonfox dracula gruvbox
}

# Traduce el nombre corto que se muestra al usuario al colorscheme real
_themekey() {
  case "$1" in
  dawn) echo "rose-pine-dawn" ;;
  frappe) echo "catppuccin-frappe" ;;
  macchiato) echo "catppuccin-macchiato" ;;
  moon) echo "rose-pine-moon" ;;
  mocha) echo "catppuccin-mocha" ;;
  pine) echo "rose-pine" ;;
  carbon) echo "carbonfox" ;;
  *) echo "$1" ;;
  esac
}

# Selector de tema con vista previa: al moverse por la lista, la ventana toma
# el color de la opcion enfocada. Al salir se regresa al tema que tenia; aplicar
# el elegido le toca a quien llama (theme, wtheme, dtheme).
# La vista previa arranca apagada y se enciende al terminar de cargar la lista:
# si no, el primer elemento recibe foco al llegar por el pipe, antes de que
# pos() pueda mover el cursor, y la ventana parpadea con ese tema
_nvtheme() {
  local actual t picked pos=0 i=0
  actual=$(_wezscheme "$(_curtheme)")

  # arrancar con el cursor en el tema actual; si no esta en la lista, se queda
  # en el primero pero sin previsualizarlo hasta que el usuario se mueva
  for t in ${(f)"$(_themes)"}; do
    (( i++ ))
    [[ "$(_wezscheme "$(_themekey "$t")")" == "$actual" ]] && pos=$i
  done
  local al_cargar="load:rebind(focus)"
  (( pos > 0 )) && al_cargar="load:pos($pos)+rebind(focus)"

  picked=$(
    for t in ${(f)"$(_themes)"}; do
      printf '%s\t%s\n' "$t" "$(_wezscheme "$(_themekey "$t")")"
    done | fzf \
      --delimiter='\t' \
      --with-nth=1 \
      --accept-nth=1 \
      --bind 'start:unbind(focus)' \
      --bind "$al_cargar" \
      --bind 'focus:execute-silent:printf "\033]1337;SetUserVar=THEME=%s\007" "$(printf %s {2} | base64)" > /dev/tty' \
      --prompt=" Theme > " \
      --height=35% \
      --layout=reverse \
      --border=rounded \
      --info=hidden \
      --header="Color Theme"
  )

  if [[ -n "$actual" ]]; then
    printf '\033]1337;SetUserVar=THEME=%s\007' "$(printf %s "$actual" | base64)" >/dev/tty
  fi
  print -r -- "${picked%%$'\t'*}"
}

# OpenCode nombra sus temas distinto y no tiene todas las variantes:
# rose-pine es uno solo y catppuccin a secas es el mocha
_octheme() {
  # OpenCode es opcional y su tui.json no esta versionado
  [ -f ~/.config/opencode/tui.json ] || return 0

  local oc
  case "$1" in
  catppuccin-frappe) oc="catppuccin-frappe" ;;
  catppuccin-macchiato) oc="catppuccin-macchiato" ;;
  catppuccin*) oc="catppuccin" ;;
  rose-pine*) oc="rosepine" ;;
  onedark*) oc="one-dark" ;;
  *) oc="$1" ;;
  esac
  sed -i "" "s/\"theme\": \".*\"/\"theme\": \"$oc\"/" ~/.config/opencode/tui.json
}

# Reescribe 'default_colorscheme' en ui.colorscheme.lua, que es de donde
# LazyVim toma el tema cuando no viene NVIM_THEME
_nvdefault() {
  sed -i "" \
    "s/local default_colorscheme = \".*\"/local default_colorscheme = \"$1\"/" \
    "$HOME/workflow/ide/lua/plugins/ui.colorscheme.lua"
}

# Archivo donde 'theme' guarda el tema de la ventana de WezTerm: los colores
# se aplican a toda la ventana (todos sus tabs), asi que el tema no puede vivir
# solo en la shell que corrio 'theme'. La llave lleva el socket del proceso de
# WezTerm porque los ids de ventana se reinician al volver a abrirlo
_wintheme_file() {
  [[ -n "$WEZTERM_PANE" && -n "$WEZTERM_UNIX_SOCKET" ]] || return 1
  (( $+commands[wezterm] )) || return 1
  local win
  win=$(wezterm cli list 2>/dev/null | awk -v p="$WEZTERM_PANE" 'NR > 1 && $3 == p { print $1; exit }')
  [[ -n "$win" ]] || return 1
  print -r -- "${XDG_STATE_HOME:-$HOME/.local/state}/workflow/themes/${WEZTERM_UNIX_SOCKET:t}-$win"
}

# Guarda el tema de la ventana y borra los de sesiones de WezTerm ya cerradas
_wintheme_save() {
  local file f
  file=$(_wintheme_file) || return
  mkdir -p "${file:h}"
  for f in "${file:h}"/*(N); do
    [[ "${f:t}" == "${WEZTERM_UNIX_SOCKET:t}"-* ]] || rm -f "$f"
  done
  print -r -- "$1" >"$file"
}

# El tema de esta ventana: el que haya fijado 'theme' en cualquiera de sus
# tabs, o el de esta shell fuera de WezTerm, o si no, el default de WezTerm
# con el que se abrio, traducido de vuelta a su nombre
_curtheme() {
  local file
  if file=$(_wintheme_file) && [[ -s "$file" ]]; then
    print -r -- "$(<"$file")"
    return
  fi

  if [[ -n "$WORKFLOW_THEME" ]]; then
    print -r -- "$WORKFLOW_THEME"
    return
  fi

  local scheme t
  scheme=$(sed -n 's/^config\.color_scheme = "\(.*\)"/\1/p' "$HOME/workflow/.wezterm.lua" | head -1)
  [[ -z "$scheme" ]] && return

  for t in ${(f)"$(_allkeys)"}; do
    if [[ "$(_wezscheme "$t")" == "$scheme" ]]; then
      print -r -- "$t"
      return
    fi
  done
}

# Selector de tema que ademas lo aplica a la ventana, para que la terminal y
# el Neovim que se abra enseguida queden en el mismo. No puede devolverlo por
# stdout: 'theme' exporta WORKFLOW_THEME y eso se perderia en la subshell
_nvtheme_apply() {
  local picked
  picked=$(_nvtheme)
  [[ -z "$picked" ]] && return 1
  theme "$picked"
}

# -------------------------------------------------------------------
# Abre Neovim con el tema actual de la terminal
#
# Uso:
#   'nv'           -> abre Neovim.
#   'nv [arch]'    -> abre archivo.
#   'nv -t [arch]' -> selector de tema antes de abrir.
# -------------------------------------------------------------------
nv() {
  if [[ "$1" == "-t" || "$1" == "--theme" ]]; then
    shift
    _nvtheme_apply || return
  fi
  NVIM_THEME="$(_curtheme)" nvim "$@"
}

_wezscheme() {
  case "$1" in
  catppuccin | catppuccin-mocha) echo "Catppuccin Mocha" ;;
  catppuccin-macchiato) echo "Catppuccin Macchiato" ;;
  catppuccin-frappe) echo "Catppuccin Frappe" ;;
  catppuccin-latte) echo "Catppuccin Latte" ;;
  onedark) echo "OneDark (base16)" ;;
  onedark_dark) echo "One Half Black (Gogh)" ;;
  rose-pine | rose-pine-moon | rose-pine-dawn) echo "$1" ;;
  carbonfox) echo "carbonfox" ;;
  dracula) echo "Dracula" ;;
  gruvbox) echo "GruvboxDark" ;;
  *) return 1 ;;
  esac
}

# -------------------------------------------------------------------
# Cambia el tema de la ventana actual: WezTerm, OpenCode y el Neovim que
# se abra desde aqui o desde otro tab de la misma ventana con nv/nvp/nvd
# (no toca el default de LazyVim ni el de WezTerm, ni las demas ventanas)
#
# Uso:
#   'theme'        -> selector de tema.
#   'theme [tema]' -> aplica directamente el tema indicado.
# -------------------------------------------------------------------
theme() {
  local theme="$1"
  [[ -z "$theme" ]] && theme=$(_nvtheme)
  [[ -z "$theme" ]] && return
  theme=$(_themekey "$theme")

  local wezterm_scheme
  wezterm_scheme=$(_wezscheme "$theme") || {
    echo "Tema desconocido: $theme"
    return 1
  }
  [[ "$theme" == "catppuccin" ]] && theme="catppuccin-mocha"

  # el tema es de esta ventana de WezTerm (y sus tabs, como los de 'ot'):
  # asi nv/nvp/nvd lo siguen sin afectar lo que abran las demas ventanas
  _wintheme_save "$theme"
  export WORKFLOW_THEME="$theme"
  printf '\033]1337;SetUserVar=THEME=%s\007' "$(printf '%s' "$wezterm_scheme" | base64)"
  _octheme "$theme"
}

# -------------------------------------------------------------------
# Ventana con tema aleatorio. La abre shortcuts/wezterm-random.sh con
# WORKFLOW_RANDOM_THEME=1; se aplica en el primer prompt porque el tema
# solo lo puede pedir la shell de la propia ventana
# -------------------------------------------------------------------
_wf_random_theme_once() {
  add-zsh-hook -d precmd _wf_random_theme_once
  unset WORKFLOW_RANDOM_THEME

  local actual t
  local -a opciones
  actual=$(_curtheme)
  for t in ${(f)"$(_themes)"}; do
    [[ "$t" == dawn || "$(_themekey "$t")" == "$actual" ]] || opciones+=("$t")
  done
  (( ${#opciones[@]} )) && theme "${opciones[RANDOM % ${#opciones[@]} + 1]}"
}

if [[ -z "$NVIM" && "$WORKFLOW_RANDOM_THEME" == "1" ]]; then
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd _wf_random_theme_once
fi

# -------------------------------------------------------------------
# Fija el tema por defecto de WezTerm: el que usan las ventanas nuevas
# y las que no han cambiado de tema con 'theme'
#
# Uso:
#   'wtheme'        -> selector de tema.
#   'wtheme [tema]' -> fija directamente el tema indicado.
# -------------------------------------------------------------------
wtheme() {
  local theme="$1"
  [[ -z "$theme" ]] && theme=$(_nvtheme)
  [[ -z "$theme" ]] && return
  theme=$(_themekey "$theme")

  local wezterm_scheme
  wezterm_scheme=$(_wezscheme "$theme") || {
    echo "Tema desconocido: $theme"
    return 1
  }

  sed -i "" "s/config.color_scheme = \".*\"/config.color_scheme = \"$wezterm_scheme\"/" "$HOME/workflow/.wezterm.lua"
  echo "Tema por defecto de WezTerm: $wezterm_scheme"
}

# -------------------------------------------------------------------
# Fija el tema por defecto de LazyVim: el que usa 'nvim' cuando no se
# le pasa NVIM_THEME (es decir, cuando no se abre con 'nv', 'nvp' o 'nvd')
#
# Uso:
#   'dtheme'        -> selector de tema.
#   'dtheme [tema]' -> fija directamente el tema indicado.
# -------------------------------------------------------------------
dtheme() {
  local theme="$1"
  [[ -z "$theme" ]] && theme=$(_nvtheme)
  [[ -z "$theme" ]] && return
  theme=$(_themekey "$theme")

  _wezscheme "$theme" >/dev/null || {
    echo "Tema desconocido: $theme"
    return 1
  }
  [[ "$theme" == "catppuccin" ]] && theme="catppuccin-mocha"

  _nvdefault "$theme"
  echo "Tema por defecto de LazyVim: $theme"
}

# -------------------------------------------------------------------
# Helper: selector de proyecto con fzf dentro de un directorio
# -------------------------------------------------------------------
_selproject() {
  ls -1 "$1" | fzf \
    --prompt=" Project > " \
    --height=25% \
    --layout=reverse \
    --border=rounded \
    --info=hidden \
    --header="Projects"
}

# -------------------------------------------------------------------
# Helper: selecciona proyecto con fzf, luego tema, abre README.md > package.json > bare
# -------------------------------------------------------------------
_nvproject() {
  local project_dir="$1" flag="$2"
  local selected
  selected=$(_selproject "$project_dir")
  [[ -z "$selected" ]] && return

  if [[ "$flag" == "-t" || "$flag" == "--theme" ]]; then
    _nvtheme_apply || return
  fi

  cd "$project_dir/$selected"

  local theme
  theme="$(_curtheme)"

  if [[ -f "README.md" ]]; then
    NVIM_THEME="$theme" nvim "README.md"
  elif [[ -f "package.json" ]]; then
    NVIM_THEME="$theme" nvim "package.json"
  elif [[ -f "CLAUDE.md" ]]; then
    NVIM_THEME="$theme" nvim "CLAUDE.md"
  else
    NVIM_THEME="$theme" nvim
  fi
}

# -------------------------------------------------------------------
# nvp -> selecciona proyecto de ~/Projects
# nvd -> selecciona proyecto de ~/Development
#
# Con -t agregan el selector de tema antes de abrir.
# -------------------------------------------------------------------
nvp() { _nvproject "$HOME/Projects" "$1" }
nvd() { _nvproject "$HOME/Development" "$1" }

# -------------------------------------------------------------------
# gtp -> selecciona proyecto de ~/Projects y entra a la carpeta
# gtd -> selecciona proyecto de ~/Development y entra a la carpeta
# -------------------------------------------------------------------
_gtproject() {
  local project_dir="$1"
  local selected
  selected=$(_selproject "$project_dir")
  [[ -z "$selected" ]] && return
  cd "$project_dir/$selected"
}

gtp() { _gtproject "$HOME/Projects" }
gtd() { _gtproject "$HOME/Development" }

# -------------------------------------------------------------------
# Selecciona un servidor del CSV y se conecta por SSH
# -------------------------------------------------------------------
sssh() {
  local csv_file="$HOME/workflow/.wallet/ssh.csv"
  local pem_dir="$HOME/workflow/.wallet/pem"

  [[ ! -f "$csv_file" ]] && echo "$csv_file not found" && return 1

  local selected=$(awk -F',' 'NR>1 {printf "%-4s %-4s %-25s %s\n", NR, $1, $2, $4}' "$csv_file" | fzf \
    --prompt=" SSH > " \
    --height=40% \
    --layout=reverse \
    --border=rounded \
    --info=hidden \
    --header="Line Type Name                         Host")

  [[ -z "$selected" ]] && return

  local line_num=$(echo "$selected" | awk '{print $1}')
  local line=$(sed -n "${line_num}p" "$csv_file")
  local name=$(echo "$line" | cut -d',' -f2 | tr -d '\r')
  local user=$(echo "$line" | cut -d',' -f3 | tr -d '\r')
  local ip=$(echo "$line" | cut -d',' -f4 | tr -d '\r')
  local pem=$(echo "$line" | cut -d',' -f5 | tr -d '\r')

  echo "Conecting to $name ($ip)..."
  chmod 600 "$pem_dir/$pem"
  ssh -i "$pem_dir/$pem" "$user@$ip"
}

# -------------------------------------------------------------------
# Selecciona una sesion de Claude del CSV y la retoma
#
# 'ccs' -> selector de sesion; entra al directorio donde se creo y la retoma.
# Claude guarda cada sesion en la carpeta de su proyecto y --resume solo la
# encuentra desde ese directorio, que se saca del propio archivo de la sesion
# -------------------------------------------------------------------
ccs() {
  local csv_file="$HOME/workflow/.wallet/sessions.csv"

  [[ ! -f "$csv_file" ]] && echo "$csv_file not found" && return 1

  local selected
  selected=$(awk -F',' 'NR>1 && NF>=2 { gsub(/\r/, ""); printf "%s\t%s\n", $1, $2 }' "$csv_file" | fzf \
    --delimiter='\t' \
    --with-nth=1 \
    --prompt=" Claude > " \
    --height=40% \
    --layout=reverse \
    --border=rounded \
    --info=hidden \
    --header="Sesiones")

  [[ -z "$selected" ]] && return

  local id="${selected##*$'\t'}"
  local -a found=(~/.claude/projects/*/"$id".jsonl(N))
  if (( ${#found} == 0 )); then
    echo "No encontre la sesion $id en ~/.claude/projects"
    return 1
  fi

  local dir
  dir=$(grep -m1 -o '"cwd":"[^"]*"' "${found[1]}" | cut -d'"' -f4)
  [[ -n "$dir" && -d "$dir" ]] && cd "$dir"

  claude --resume "$id"
}
