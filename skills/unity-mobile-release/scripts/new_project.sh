#!/bin/bash
# Add iOS settings and build scripts to a Unity project (creates it when missing).
# Usage: new_project.sh <GameName> <bundle.id>   (projects live in $UNITY_ROOT, default ~/UnityGames)
set -euo pipefail
NAME="${1:?game name missing}"
BUNDLE="${2:?bundle id missing}"
SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
ROOT="${UNITY_ROOT:-$HOME/UnityGames}"
PROJ="$ROOT/$NAME"
UNITY=$(ls -d /Applications/Unity/Hub/Editor/6*/Unity.app/Contents/MacOS/Unity 2>/dev/null | sort -V | tail -1)
[ -x "$UNITY" ] || { echo "Unity 6 not found. Run check_env.sh"; exit 1; }
mkdir -p "$ROOT"

# Best: create the project in Unity Hub from the "Universal 3D" template (URP included),
# save it in $UNITY_ROOT/<GameName>, close Unity, then run this script.
if [ ! -d "$PROJ/Assets" ]; then
  echo "→ No project yet: creating an empty one (Built-in RP). For URP, create it in the Hub first."
  "$UNITY" -batchmode -quit -nographics -createProject "$PROJ" -logFile "$ROOT/$NAME-create.log"
fi

mkdir -p "$PROJ/Assets/Editor" "$PROJ/Assets/Scripts" "$PROJ/Assets/Scenes" "$PROJ/Assets/ThirdParty"
cp "$SKILL_DIR"/templates/Editor/*.cs "$PROJ/Assets/Editor/"


cat > "$PROJ/game.env" <<EOF
GAME_NAME="$NAME"
BUNDLE_ID="$BUNDLE"
EOF

echo "→ Applying iOS settings"
"$UNITY" -batchmode -quit -nographics -projectPath "$PROJ" \
  -executeMethod ProjectSetup.ApplyIOSDefaults -bundleId "$BUNDLE" -productName "$NAME" \
  -logFile "$ROOT/$NAME-setup.log" || { echo "Failed, see $ROOT/$NAME-setup.log"; exit 1; }

cat > "$PROJ/.gitignore" <<'EOF'
/[Ll]ibrary/
/[Tt]emp/
/[Oo]bj/
/[Bb]uild/
/[Bb]uilds/
/[Ll]ogs/
/[Uu]ser[Ss]ettings/
*.csproj
*.sln
.DS_Store
EOF
[ -d "$PROJ/.git" ] || git -C "$PROJ" init -q; git -C "$PROJ" add -A && git -C "$PROJ" commit -qm "Init $NAME"
echo "✅ Done: $PROJ"
