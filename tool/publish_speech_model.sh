#!/usr/bin/env bash
# Makes the speech model for offline mode and publishes it as a release of
# its own, unless it's there already. See tool/speech_model.md.
#
#     tool/publish_speech_model.sh               # needs GH_TOKEN
#     tool/publish_speech_model.sh --make-only   # publishes nothing
#
# WORK is where the files go (about 6 GB); what's already in it is used.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work=${WORK:-$(mktemp -d)}
mkdir -p "$work"

# Name, size and checksum are what the app expects.
config=lib/core/config.dart
path=$(grep -oE "speech-model-[0-9]+/[A-Za-z0-9._-]+\.bin" $config)
tag=${path%%/*}
name=${path#*/}
size=$(grep -oE "speechModelSize = [0-9]+" $config | grep -oE "[0-9]+$")
sha=$(grep -A1 "speechModelSha256" $config | grep -oE "[0-9a-f]{64}")
[ -n "$tag" ] && [ -n "$name" ] && [ -n "$size" ] && [ -n "$sha" ]
repo=Mujtaba19938/convora-_ai-voice-recorder-and-note-taker
url=https://github.com/$repo/releases/download/$path

revision=ece8c4584a97390e737898af264a4385978d1564
tuned=https://huggingface.co/umairmukati/urdu-whisper-turbo/resolve/$revision/model.safetensors
tuned_sha=9dba8312d86729ef040fa130b4166874d2c65a4c29e3831633f84ca233e937bf
official=https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/ggml-large-v3-turbo.bin
official_sha=1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69

check() { echo "$2  $1" | sha256sum --check --quiet; }

# fetch URL FILE SHA256
fetch() {
  if [ -f "$2" ] && check "$2" "$3"; then return; fi
  curl -fsSL --retry 5 --retry-all-errors -o "$2" "$1"
  check "$2" "$3"
}

build_quantizer() {
  # The same whisper.cpp as in the app.
  local cmake=packages/offline_speech/src/CMakeLists.txt
  fetch "$(grep -oE "https://github.com/ggml-org/whisper.cpp/archive/[0-9a-f]+\.tar\.gz" $cmake)" \
    "$work/whisper.tar.gz" "$(grep -oE "SHA256=[0-9a-f]{64}" $cmake | cut -d= -f2)"
  mkdir -p "$work/whisper"
  tar xzf "$work/whisper.tar.gz" -C "$work/whisper" --strip-components=1
  # The same file has to come out on every machine: nothing tuned to this
  # one, and no multiply and add in one step, which rounds differently.
  cmake -S "$work/whisper" -B "$work/build" -DCMAKE_BUILD_TYPE=Release \
    -DGGML_NATIVE=OFF -DBUILD_SHARED_LIBS=OFF -DWHISPER_BUILD_TESTS=OFF \
    -DCMAKE_C_FLAGS=-ffp-contract=off -DCMAKE_CXX_FLAGS=-ffp-contract=off \
    >"$work/cmake.log"
  cmake --build "$work/build" --target whisper-quantize -j"$(nproc)" \
    >>"$work/cmake.log"
}

make_model() {
  local jobs=() job
  fetch "$tuned" "$work/model.safetensors" "$tuned_sha" & jobs+=($!)
  fetch "$official" "$work/official.bin" "$official_sha" & jobs+=($!)
  build_quantizer & jobs+=($!)
  for job in "${jobs[@]}"; do wait "$job"; done
  python3 -m venv "$work/venv"
  "$work/venv/bin/pip" install -q "numpy>=2,<3" "safetensors>=0.5,<1"
  "$work/venv/bin/python" "$root/tool/speech_model_convert.py" \
    "$work/official.bin" "$work/model.safetensors" "$work/f16.bin"
  # c593dc15... is right: tells which step went wrong when the end isn't.
  sha256sum "$work/f16.bin"
  "$work/build/bin/whisper-quantize" "$work/f16.bin" "$work/$name" q4_0 \
    >"$work/quantize.log"
}

if [ "${1:-}" != --make-only ]; then
  # A release that isn't there is a 404, which is fine; anything else isn't.
  if there=$(gh api "repos/$repo/releases/tags/$tag" --jq \
    ".assets[] | select(.name == \"$name\") | .digest" 2>"$work/gh.log"); then
    if [ "$there" = "sha256:$sha" ]; then
      echo "$path is published already."
      exit 0
    fi
    echo "::error::Release $tag is there, but without the right $name"
    exit 1
  elif ! grep -q "HTTP 404" "$work/gh.log"; then
    cat "$work/gh.log"
    exit 1
  fi
fi

make_model
check "$work/$name" "$sha" || {
  echo "::error::The speech model came out different from the one in $config"
  exit 1
}
echo "Made $name: $size bytes, $sha"
if [ "${1:-}" = --make-only ]; then exit 0; fi

cat >"$work/notes.md" <<NOTES
The speech model Convora downloads when offline mode is turned on. It isn't an app: to install Convora, use the latest release.

**Urdu Whisper turbo** by Umair Mukati, repacked to a smaller size (Q4_0) for whisper.cpp. Nothing else was changed.

- Original: https://huggingface.co/umairmukati/urdu-whisper-turbo (revision \`$revision\`), based on OpenAI's Whisper large-v3-turbo (MIT)
- Licence: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), for the original and for this file
- SHA-256: \`$sha\`
NOTES
# Not the latest release: the app looks for its own updates there.
gh release create "$tag" "$work/$name" --repo "$repo" --latest=false \
  --target "${GITHUB_SHA:-main}" --title "Speech model for offline mode" \
  --notes-file "$work/notes.md"

# As a phone gets it, without signing in.
curl -fsSL --retry 8 --retry-all-errors -o "$work/back.bin" "$url"
check "$work/back.bin" "$sha"
echo "Published $url"
