#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

cd "$PROJECT_DIR"
python3 -m unittest discover -s "$PROJECT_DIR/../scripts/tests" -v
swift test
"$PROJECT_DIR/build-app.sh" debug

echo ""
echo "✅ 自动测试与调试构建全部通过"
