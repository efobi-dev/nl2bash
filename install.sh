#!/usr/bin/env bash

# Installer for nl2bash

set -e

echo "Installing nl2bash..."

TARGET_RC=""
if [ -n "$BASH_VERSION" ]; then
    TARGET_RC="$HOME/.bashrc"
    echo "Detected bash. Will install to $TARGET_RC"
elif [ -n "$ZSH_VERSION" ]; then
    TARGET_RC="$HOME/.zshrc"
    echo "Detected zsh. Will install to $TARGET_RC"
else
    # Fallback to checking default shell
    if [[ "$SHELL" == *"zsh"* ]]; then
        TARGET_RC="$HOME/.zshrc"
    else
        TARGET_RC="$HOME/.bashrc"
    fi
    echo "Using default shell config ($TARGET_RC)"
fi

if grep -q "nl2bash.sh" "$TARGET_RC" 2>/dev/null; then
    echo "nl2bash is already installed in $TARGET_RC"
    exit 0
fi

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/nl2bash.sh"

cat << EOF >> "$TARGET_RC"

# nl2bash
export OPENROUTER_API_KEY="sk-or-..." # TODO: Replace with your actual key
export NL2BASH_MODEL="openai/gpt-4o-mini"
source "$SCRIPT_PATH"
EOF

echo "Installation complete!"
echo "Please edit $TARGET_RC to set your OPENROUTER_API_KEY, then run:"
echo "  source $TARGET_RC"
