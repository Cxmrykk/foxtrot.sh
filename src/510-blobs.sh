# shellcheck shell=bash
# -----------------------------------------------------------------------------
#  Blobs (stored files)
# -----------------------------------------------------------------------------
blobs_menu() {
  local start=0 c n id sz mime when file size
  local -a ids mimes items
  while :; do
    busy "Loading blobs$S_ELL"
    if ! api GET /v1/blobs; then msg err "$API_ERROR"; return; fi
    ids=() mimes=() items=()
    while IFS=$'\t' read -r id sz mime when; do
      ids+=("$id"); mimes+=("$mime")
      items+=("$(printf '%-34s %10s  %-28s %s' "$id" "$sz" "$mime" "$CD$when$C0")")
    done < <(jqr '.blobs | sort_by(.created) | reverse | .[] | [.id, (.size | hs), (.mime | nz), (.created | day)] | @tsv' <<<"$API_BODY")
    n=${#ids[@]}
    items+=("$CG+ Upload a file$C0")
    MENU_START=$start
    menu "Blobs" "$n stored file(s) $S_SEP usable in commands as {\"blob\": \"<id>\"}" "${items[@]}" || return
    c=$MENU_INDEX
    start=$c
    if (( c == n )); then
      screen "Upload a file" "Up to 64 MB"
      ask_file file "File to upload" || continue
      size=$(stat -c %s -- "$file" 2>/dev/null || echo 0)
      if (( size > 67108864 )); then msg err "Blobs are limited to 64 MB."; continue; fi
      mime=$(file --mime-type -b -- "$file" 2>/dev/null) || mime=""
      [[ -z $mime ]] && mime=application/octet-stream
      [[ $file == *.xpi ]] && mime=application/x-xpinstall
      busy "Uploading ${file##*/}$S_ELL"
      if api_upload /v1/blobs "$file" "$mime"; then
        id=$(jq -r '.blob.id' <<<"$API_BODY")
        if menu "Uploaded" "Blob id: $id" "Copy the id" "Done" && (( MENU_INDEX == 0 )); then copy_msg "$id"; fi
      else
        msg err "$API_ERROR"
      fi
      continue
    fi
    id=${ids[c]}
    menu "Blob $id" "${mimes[c]}" "Download it" "Copy its id" "Delete it" || continue
    case $MENU_INDEX in
      0) screen "Download blob $id"
         ask_save file "Save to" "$FOXTROT_DOWNLOADS/$id.$(ext_for_mime "${mimes[c]}")" || continue
         busy "Downloading$S_ELL"
         if api_download "/v1/blobs/$id" "$file"; then after_save "$file"; else msg err "$API_ERROR"; fi ;;
      1) copy_msg "$id" ;;
      2) if confirm "Delete blob $id?" no; then
           busy "Deleting$S_ELL"
           if api DELETE "/v1/blobs/$id"; then msg ok "Blob deleted."; else msg err "$API_ERROR"; fi
         fi ;;
    esac
  done
}
