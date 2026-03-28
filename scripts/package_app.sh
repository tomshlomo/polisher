#!/bin/zsh

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
app_name="Polisher"
bundle_id="com.tomshlomo.polisher"
bundle_dir="$repo_root/dist/$app_name.app"
contents_dir="$bundle_dir/Contents"
macos_dir="$contents_dir/MacOS"
resources_dir="$contents_dir/Resources"
binary_name="polisher"
module_cache_dir="$repo_root/.build/ModuleCache"

cd "$repo_root"
mkdir -p "$module_cache_dir"

export CLANG_MODULE_CACHE_PATH="$module_cache_dir"
export SWIFTPM_MODULECACHE_OVERRIDE="$module_cache_dir"

echo "Building release binary..."
swift build -c release
bin_path="$(swift build -c release --show-bin-path)"

rm -rf "$bundle_dir"
mkdir -p "$macos_dir" "$resources_dir"

cp "$bin_path/$binary_name" "$macos_dir/$binary_name"
chmod +x "$macos_dir/$binary_name"

cat > "$contents_dir/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "https://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$app_name</string>
    <key>CFBundleExecutable</key>
    <string>$binary_name</string>
    <key>CFBundleIdentifier</key>
    <string>$bundle_id</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$app_name</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAccessibilityUsageDescription</key>
    <string>Polisher needs Accessibility access to read selected text and replace it with the polished result.</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$bundle_dir"

echo
echo "Created $bundle_dir"
echo "Launch it with:"
echo "  open '$bundle_dir'"
echo
echo "On first launch, Polisher will prompt for the OpenAI API key and store it in Keychain."
