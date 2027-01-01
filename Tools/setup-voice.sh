#!/bin/zsh
# Optional, per-user Piper installation. Never run as root.
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
if [[ "$EUID" -eq 0 ]]; then print -u2 "Run as a regular user."; exit 1; fi
base="${ARGON_VOICE_HOME:-$HOME/Library/Application Support/Argon Studio/VoiceTools}"
model="fa_IR-amir-medium.onnx"
remote="https://huggingface.co/rhasspy/piper-voices/resolve/8d2c956a41f53fda9e69322732b123196795ab29/fa/fa_IR/amir/medium"
if ! command -v uv >/dev/null; then
  print -u2 "Install uv and a local Python 3.12 first, or choose an existing Piper installation inside Sound."
  exit 1
fi
if [[ "$base" != /* || -L "$base" || -L "$base/voices" || -L "$base/runtime" ]]; then
  print -u2 "Choose a dedicated local folder with an absolute path."; exit 1
fi
mkdir -p "$base/voices" work/uv-cache
verify() {
  local actual
  actual=$(/usr/bin/shasum -a 256 "$1" | /usr/bin/cut -d " " -f1)
  [[ "$actual" == "$2" ]]
}
fetch_model_file() {
  local name="$1" expected="$2" dest="$base/voices/$1"
  if [[ -e "$dest" ]]; then
    if verify "$dest" "$expected"; then return 0; fi
    print -u2 "A different file already exists at $dest. No file replaced."
    exit 1
  fi
  local tmp
  tmp=$(/usr/bin/mktemp "$base/voices/.argon-XXXXXXXX")
  if [[ -n "${ARGON_MODEL_CACHE:-}" && -f "$ARGON_MODEL_CACHE/$name" ]]; then
    /bin/cp "$ARGON_MODEL_CACHE/$name" "$tmp"
  else
    /usr/bin/curl --fail --location --silent --show-error --proto '=https' --max-time 420 --retry 2 "$remote/$name" -o "$tmp"
  fi
  if ! verify "$tmp" "$expected"; then
    print -u2 "Voice checksum mismatch. The temporary file was not installed."
    exit 1
  fi
  /bin/mv -n "$tmp" "$dest"
  verify "$dest" "$expected"
}
fetch_model_file "$model" e8c2f4c8381bec787bec81cedf6d0b32ddeb5eaeb136cc1c554014614eefe443
fetch_model_file "$model.json" fd8f253ea8b1233416d13fecc224ac72aede19e6eaf10a8ec9002dae46969130
export UV_CACHE_DIR="$PWD/work/uv-cache"
export UV_PYTHON_DOWNLOADS=never
if [[ -e "$base/runtime" && ! -f "$base/runtime/pyvenv.cfg" ]]; then
  print -u2 "Choose an unused folder for the voice runtime."; exit 1
fi
if [[ ! -f "$base/runtime/pyvenv.cfg" ]]; then
  uv venv --python 3.12 "$base/runtime"
fi
uv pip install --only-binary :all: --python "$base/runtime/bin/python" "piper-tts==1.9.3"
"$base/runtime/bin/piper" --version
print "Piper is ready. Reopen Argon Studio and select Sound → Piper."
print "Executable   $base/runtime/bin/piper"
print "Voice        $base/voices/$model"
