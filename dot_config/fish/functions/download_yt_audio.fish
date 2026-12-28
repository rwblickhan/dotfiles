function download_yt_audio --description "Download audio with yt-dlp, optionally uploading it to Overcast"
  argparse --ignore-unknown overcast -- $argv
  or return 1

  set -l args -x --audio-format mp3 -P ~/Documents/yt-dlp -o "%(title)s.%(ext)s"

  if not set -q _flag_overcast
    yt-dlp $args $argv
    return
  end

  set -l credentials (overcast_credentials)
  or return 1

  set -l paths (mktemp)
  yt-dlp $args --embed-metadata --embed-thumbnail --embed-chapters \
    --print-to-file after_move:filepath $paths $argv
  set -l result $status
  set -l files (cat $paths)
  rm -f $paths

  if test (count $files) -eq 0
    echo "No files downloaded, nothing to upload" >&2
    test $result -ne 0; and return $result
    return 1
  end

  set -lx OVERCAST_EMAIL $credentials[1]
  set -lx OVERCAST_PASSWORD $credentials[2]
  overcast_upload $files
  or return
  return $result
end
