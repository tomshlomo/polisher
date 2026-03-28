# Polisher

`polisher` is a macOS menu bar app that sends selected text to the OpenAI Responses API, shows a polished suggestion, and can replace the original text through macOS Accessibility APIs.

## Requirements

- macOS 15+
- Accessibility access enabled for the built app in System Settings
- an OpenAI API key, which Polisher stores in Keychain

## Config file

Polisher reads its config once at startup from:

`~/.config/polisher/config.json`

Example:

```json
{
  "model": "gpt-5-mini",
  "prompt_template": "Polish the English of the following text. Keep the original intent, content, and style. Return only the revised text.",
  "selection_shortcut": "option+e",
  "full_text_shortcut": "option+r",
  "request_timeout_seconds": 20,
  "launch_at_login": false
}
```

## Run

```bash
mkdir -p ~/.config/polisher
printf '%s\n' '{
  "model": "gpt-5-mini",
  "prompt_template": "Polish the English of the following text. Keep the original intent, content, and style. Return only the revised text.",
  "selection_shortcut": "option+e",
  "full_text_shortcut": "option+r",
  "request_timeout_seconds": 20,
  "launch_at_login": false
}' > ~/.config/polisher/config.json

swift run
```

On first launch, Polisher prompts for your OpenAI API key and stores it in Keychain. If `OPENAI_API_KEY` is already present in the launch environment, Polisher migrates it into Keychain automatically.

## Package As `.app`

Build a Finder-launchable app bundle:

```bash
./scripts/package_app.sh
```

This creates:

`dist/Polisher.app`

Open the app normally:

```bash
open dist/Polisher.app
```

On first launch, Polisher prompts for the API key and stores it in Keychain. After that, Finder launches and launch-at-login do not need any shell environment setup. Grant Accessibility permission to `Polisher.app` in System Settings > Privacy & Security > Accessibility.

## Behavior

- `selection_shortcut` captures the current selection, sends it to OpenAI, and shows a preview window.
- `full_text_shortcut` captures the entire focused text field and replaces the full contents if accepted.
- `Enter` in the preview window replaces the original text.
- `Esc` closes the preview without replacing.
- `Cmd+C` copies the suggestion to the clipboard and closes the preview without replacing.
- Use `Set API Key…` from the menu bar to replace the stored key later.

## Notes

- Launch at login uses `SMAppService` and typically only works once the executable is packaged as an app bundle.
- Text capture and replacement are limited to controls that expose editable text through macOS Accessibility APIs.
- The generated bundle is ad-hoc signed for local use. If you want to distribute it, the next step is proper Developer ID signing and notarization.
