# Sourced by build.sh. Remove only metadata rejected by codesign from generated
# app files. Keep quarantine and unrelated attributes. Do not follow symlinks.
clean_bundle_metadata() {
  local bundle_path="$1"
  local item attributes attribute
  if [[ ! -d "$bundle_path" || -L "$bundle_path" ]]; then
    printf 'Expected a generated app directory: %s\n' "$bundle_path" >&2
    return 1
  fi
  while IFS= read -r -d '' item; do
    if ! attributes="$(/usr/bin/xattr "$item")"; then
      printf 'Cannot inspect app metadata: %s\n' "$item" >&2
      return 1
    fi
    for attribute in com.apple.FinderInfo com.apple.ResourceFork; do
      if [[ $'\n'"$attributes"$'\n' == *$'\n'"$attribute"$'\n'* ]]; then
        if ! /usr/bin/xattr -d "$attribute" "$item"; then
          printf 'Cannot remove %s from %s\n' "$attribute" "$item" >&2
          return 1
        fi
      fi
    done
  done < <(/usr/bin/find "$bundle_path" \( -type f -o -type d \) -print0)
}
