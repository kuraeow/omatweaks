#!/usr/bin/env bash
set -euo pipefail
entry="$HOME/.local/share/applications/folio.desktop"
bindings="$HOME/.config/hypr/bindings.lua"
state="$HOME/.local/state/kuraeow.dock/folio"
marker='# kuraeow.dock Folio'
if [[ -e $entry ]] && ! grep -Fxq "$marker" "$entry"; then
  echo "Уже существует пользовательский ярлык Folio." >&2
  exit 1
fi
# "Show in folder" uses D-Bus activation, bypassing the desktop entry.
service_dir="${XDG_DATA_HOME:-$HOME/.local/share}/dbus-1/services"
service="$service_dir/org.freedesktop.FileManager1.service"
service_entry() {
  printf '%s\n' '[D-BUS Service]' 'Name=org.freedesktop.FileManager1' \
    "Exec=\"$HOME/.local/bin/folio\" --file-manager-service" "$marker"
}
sync_service() {
  if [[ -e $service || -L $service ]]; then
    if [[ -L $service ]] || ! service_entry | cmp -s - "$service"; then
      [[ $1 == --remove ]] && return 0
      echo "Refusing to replace a custom FileManager1 service: $service" >&2
      return 1
    fi
    [[ $1 == --remove ]] || return 0
    mv "$service" "$backup/"
  else
    [[ $1 != --remove ]] || return 0
    install -d "$service_dir"
    service_entry > "$service"
  fi
  dbus-send --session --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ReloadConfig >/dev/null || true
}
launcher_block() {
  cat <<'LUA'
-- begin kuraeow.dock Folio
o.rebind("SUPER + SHIFT + F", "File manager", o.launch([["$HOME/.local/bin/folio"]]))
o.rebind("SUPER + ALT + SHIFT + F", "File manager (cwd)", o.launch([["$HOME/.local/bin/folio" "$(omarchy-cmd-terminal-cwd)"]]))
-- end kuraeow.dock Folio
LUA
}
if [[ $1 == --check ]]; then
  service_entry | cmp -s - "$service"
  grep -Fxq "Exec=$HOME/.local/bin/folio %U" "$entry"
  launcher_block | cmp - <(sed -n '/^-- begin kuraeow.dock Folio$/,/^-- end kuraeow.dock Folio$/p' "$bindings")
  exit
fi
backup=$(mktemp -d "$state/launchers-XXXXXXXX")
cp -p "$bindings" "$backup/bindings.lua"
if [[ -e $entry ]]; then cp -p "$entry" "$backup/folio.desktop"; fi
sed '/^-- begin kuraeow.dock Folio$/,/^-- end kuraeow.dock Folio$/d' "$bindings" > "$backup/new.lua"
if [[ $1 == --install ]]; then
  { sed "s|^Exec=folio |Exec=$HOME/.local/bin/folio |" /usr/share/applications/folio.desktop; echo "$marker"; } > "$backup/new.desktop"
  desktop-file-validate "$backup/new.desktop"
  launcher_block >> "$backup/new.lua"
fi
cp "$backup/new.lua" "$bindings"
hyprctl reload
sleep 0.4
errors=$(hyprctl configerrors)
if [[ -n "$errors" ]]; then
  cp -p "$backup/bindings.lua" "$bindings"
  hyprctl reload
  echo "$errors" >&2
  exit 1
fi
if [[ $1 == --install ]]; then
  install -Dm644 "$backup/new.desktop" "$entry"
elif [[ -f $entry ]]; then
  mv "$entry" "$backup/removed.desktop"
fi
sync_service "$1"
update-desktop-database "$HOME/.local/share/applications"
