#!/bin/bash
set -e

VERSION="${1:-0.1.0}"
REPO="AdrianSimionov/macau"
TAG="v${VERSION}"

echo "=== Preparing release ${TAG} ==="

# Check if gh is available
if ! command -v gh &>/dev/null; then
    echo "Error: gh (GitHub CLI) is required. Install with: brew install gh"
    exit 1
fi

# Check if authenticated
if ! gh auth status &>/dev/null; then
    echo "Error: Not authenticated with GitHub. Run: gh auth login"
    exit 1
fi

# Check working tree is clean
if [ -n "$(git status --porcelain)" ]; then
    echo "Error: Working tree is not clean. Commit or stash changes first."
    git status --short
    exit 1
fi

# Build
echo "Building..."
ARCH=$(uname -m) make clean
ARCH=$(uname -m) make

# Run tests
echo "Running tests..."
bash run_tests.sh

# Build docs
echo "Building docs..."

# Create release notes
NOTES=$(cat <<EOF
## macau ${TAG}

A macOS-native scripting engine with 230+ built-in functions.

### Features
- 230+ built-in functions (string, math, file, process, window, mouse, pixel, binary, map, INI, network)
- User-defined functions with recursion and nested calls
- Full control flow (If/Select/Switch, For/While/Do)
- Maps (dictionary type with dot notation)
- Binary data with bitwise operations
- Window automation via Accessibility API
- Mouse/keyboard via CoreGraphics
- Pixel operations via ScreenCaptureKit
- Native macOS dialogs (NSAlert, NSOpenPanel, NSSavePanel)
- No external dependencies — pure Objective-C

### Installation

Quick install:

\`\`\`bash
mkdir -p ~/.local/bin
curl -L "https://github.com/AdrianSimionov/macau/releases/latest/download/macau-$(uname -m)" \
    -o ~/.local/bin/macau && chmod +x ~/.local/bin/macau
\`\`\`

Build from source:

\`\`\`bash
git clone https://github.com/AdrianSimionov/macau.git
cd macau
make
\`\`\`

### Requirements
- macOS 15.2+ (Sequoia or later)
- Xcode Command Line Tools for building from source

### Script Extension
Files use the \`.mcs\` extension (Macau Script).

### Documentation
- [Language Reference](https://adriansimionov.github.io/macau/language.html)
- [Function Reference](https://adriansimionov.github.io/macau/functions.html)
EOF
)

# Create tag
echo "Creating tag ${TAG}..."
git tag -d "${TAG}" 2>/dev/null || true
git tag -a "${TAG}" -m "Release ${TAG}"

# Push tag
echo "Pushing tag..."
git push origin "${TAG}"

# Create GitHub release
echo "Creating GitHub release..."
gh release create "${TAG}" \
    --repo "${REPO}" \
    --title "macau ${TAG}" \
    --notes "${NOTES}" \
    --draft=false \
    --prerelease=true

# Upload binaries as release assets
echo "Uploading binaries..."
gh release upload "${TAG}" \
    --repo "${REPO}" \
    --clobber \
    macau-arm64 macau-x86_64

echo ""
echo "=== Release ${TAG} created ==="
echo "https://github.com/${REPO}/releases/tag/${TAG}"
