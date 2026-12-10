# Turns a short-video URL (Instagram reel, YouTube Short, TikTok) into plain transcript text.
# Imported by hermes-agent.nix (PATH of the agent), pkgs/default.nix and parts/checks.nix (the test).
# It lives outside parts/ because import-tree would load every .nix there as a module.
# YouTube captions come first (a few seconds, no CPU); Whisper runs only when there are none.
# Stdout is the transcript and nothing else. Exit 0 with empty stdout means "no speech".
# Exit 2: bad usage or a URL outside the allowlist. Exit 3: download or transcription failed.
{
  pkgs,
  # An argument so the check can swap in a stub: the sandbox has no network.
  ytDlp ? pkgs.yt-dlp,
  # Multilingual on purpose: a ".en" model would mangle Spanish reels.
  model ? pkgs.fetchurl {
    url = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin";
    hash = "sha256-G+OpsgY4Z7k35k4ux0gzZKeZF+FX+pjF2UtcH//qmHs=";
  },
}:
pkgs.writeShellApplication {
  name = "reel-transcribe";
  runtimeInputs = [ ytDlp ] ++ (with pkgs; [
    ffmpeg-headless
    whisper-cpp
    coreutils
    findutils
    gawk
    gnused
  ]);
  text = ''
    usage() {
      echo "usage: reel-transcribe <url> | --vtt-to-text <file.vtt>" >&2
      exit 2
    }

    # shortcut: drops cue timing and tags, then every repeated line (auto-captions repeat a line while
    # it scrolls). A line a speaker really says twice is lost too; fine for notes, not for quotes.
    vtt_to_text() {
      sed -e '/^WEBVTT/d' -e '/^NOTE/d' -e '/^Kind:/d' -e '/^Language:/d' -e '/-->/d' \
        -e 's/<[^>]*>//g' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$1" | awk 'NF && !seen[$0]++' | paste -sd' ' -
    }

    [ $# -ge 1 ] || usage
    if [ "$1" = "--vtt-to-text" ]; then
      { [ $# -eq 2 ] && [ -r "$2" ]; } || usage
      vtt_to_text "$2"
      exit 0
    fi
    [ $# -eq 1 ] || usage
    input=$1

    # The agent passes whatever the user pasted, so anything that is not a known short-video host is refused
    # before yt-dlp runs (it would fetch any URL, including internal ones).
    id='[A-Za-z0-9_-]+'
    ig_re="^https://((www|m)\.)?instagram\.com/(reel|reels|p)/$id/?(\?.*)?$"
    yt_re="^https://((www|m)\.)?youtube\.com/(shorts/$id|watch\?v=$id.*)$|^https://youtu\.be/$id(\?.*)?$"
    tt_re="^https://((www|vm|vt)\.)?tiktok\.com/(@[A-Za-z0-9_.]+/video/[0-9]+|$id)/?(\?.*)?$"
    is_file=0
    if [[ $input =~ $ig_re || $input =~ $yt_re || $input =~ $tt_re ]]; then
      :
    elif [ "''${REEL_ALLOW_FILE:-}" = 1 ] && [ -f "$input" ]; then
      is_file=1 # tests only: a local audio file instead of a URL
    else
      echo "reel-transcribe: refused, not an Instagram, YouTube or TikTok video URL" >&2
      exit 2
    fi

    tmp=$(mktemp -d -t reel-transcribe.XXXXXX)
    trap 'rm -rf "$tmp"' EXIT

    # yt-dlp rewrites its cookie file as the session rotates, and the shared file may be read-only or in
    # use by another service, so it gets a private copy that is deleted with the temp dir.
    cookies=()
    if [ -n "''${REEL_COOKIES_FILE:-}" ]; then
      if [ -r "$REEL_COOKIES_FILE" ]; then
        cp "$REEL_COOKIES_FILE" "$tmp/cookies.txt"
        cookies=(--cookies "$tmp/cookies.txt")
      else
        echo "reel-transcribe: REEL_COOKIES_FILE is not readable, continuing without cookies" >&2
      fi
    fi
    common=(--no-playlist --no-warnings --cache-dir "$tmp/cache" --max-filesize 100M
      --match-filter "duration<=?300 & !is_live")

    if [ "$is_file" = 0 ] && [[ $input =~ $yt_re ]]; then
      timeout 60 yt-dlp "''${common[@]}" "''${cookies[@]}" --skip-download --write-subs --write-auto-subs \
        --sub-langs ".*-orig,en" --sub-format vtt -o "$tmp/sub" -- "$input" >&2 || true
      # shortcut: takes the first caption file by name ("-orig", the spoken language, sorts before "en.vtt"). Other
      # languages are not requested: YouTube also lists machine translations, and fetching them gave HTTP 429.
      # a video with several languages may give the wrong one. Whisper below is the fallback.
      sub=$(find "$tmp" -maxdepth 1 -name 'sub*.vtt' | sort | head -n1)
      if [ -n "$sub" ]; then
        text=$(vtt_to_text "$sub")
        if [ -n "$text" ]; then
          printf '%s\n' "$text"
          exit 0
        fi
      fi
    fi

    audio=$input
    if [ "$is_file" = 0 ]; then
      timeout 120 yt-dlp "''${common[@]}" "''${cookies[@]}" -x --audio-format wav -o "$tmp/a.%(ext)s" -- "$input" >&2 \
        || { echo "reel-transcribe: download failed" >&2; exit 3; }
      # yt-dlp exits 0 when its filter skips a video, so a missing file is the failure signal.
      [ -s "$tmp/a.wav" ] || { echo "reel-transcribe: no audio downloaded (filtered or unavailable)" >&2; exit 3; }
      audio=$tmp/a.wav
    fi

    # -t 300: Instagram reports no duration, so the yt-dlp filter cannot cap it. This keeps Whisper's run
    # time inside its 300 s timeout (it ran at about a third of real time on rubi, 4 threads).
    ffmpeg -nostdin -loglevel error -i "$audio" -t 300 -ar 16000 -ac 1 "$tmp/a16.wav" \
      || { echo "reel-transcribe: audio conversion failed" >&2; exit 3; }

    # Whisper invents text on silence ("you", "Thanks for watching"), so near-silent audio never reaches it.
    # An unparsable or "-inf" peak counts as silent. -60 dB is far below any quiet speech.
    peak=$(ffmpeg -nostdin -i "$tmp/a16.wav" -af volumedetect -f null - 2>&1 \
      | sed -n 's/.*max_volume: \(-\{0,1\}[0-9.]*\) dB.*/\1/p')
    if [ -z "$peak" ] || awk -v p="$peak" 'BEGIN { exit !(p < -60) }'; then
      echo "reel-transcribe: no speech found (silent audio)" >&2
      exit 0
    fi

    # nice: the box also serves media. -np keeps whisper's own log lines out of stdout.
    timeout 300 nice -n 10 whisper-cli -m ${model} -l auto -t "''${REEL_THREADS:-4}" -nt -np -f "$tmp/a16.wav" \
      > "$tmp/out.txt" 2> "$tmp/err.txt" \
      || { cat "$tmp/err.txt" >&2; echo "reel-transcribe: transcription failed" >&2; exit 3; }

    # Whisper marks silence as "[BLANK_AUDIO]" or "(silence)"; those are not speech.
    text=$(sed -e '/^[[:space:]]*[[(].*[])][[:space:]]*$/d' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' "$tmp/out.txt" | awk 'NF')
    if [ -z "$text" ]; then
      echo "reel-transcribe: no speech found" >&2
      exit 0
    fi
    printf '%s\n' "$text"
  '';
}
