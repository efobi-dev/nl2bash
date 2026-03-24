#!/usr/bin/env bash

# nl2bash - One-liner installer and interactive setup wizard
# https://github.com/efobi-dev/nl2bash

set -e

REPO_URL="https://raw.githubusercontent.com/efobi-dev/nl2bash/main"
CONFIG_FILE="$HOME/.nl2bashrc"
INSTALL_DIR="$HOME/.nl2bash"

# ANSI colors
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}Welcome to NL2Bash setup!${NC}\n"

_detect_rc_file() {
    if [ -n "$BASH_VERSION" ]; then
        echo "$HOME/.bashrc"
    elif [ -n "$ZSH_VERSION" ]; then
        echo "$HOME/.zshrc"
    else
        if [[ "$SHELL" == *"zsh"* ]]; then
            echo "$HOME/.zshrc"
        else
            echo "$HOME/.bashrc"
        fi
    fi
}

TARGET_RC=$(_detect_rc_file)

if [ "$1" != "--setup-only" ]; then
    echo "Creating $INSTALL_DIR..."
    mkdir -p "$INSTALL_DIR"
    
    echo "Downloading nl2bash.sh..."
    if ! curl -fsSL "$REPO_URL/nl2bash.sh" -o "$INSTALL_DIR/nl2bash.sh" 2>/dev/null; then
        echo -e "${RED}Failed to download nl2bash.sh from GitHub...${NC}"
        # Fallback if local
        if [ -f "$(dirname "$0")/nl2bash.sh" ]; then
            echo "Falling back to local nl2bash.sh"
            cp "$(dirname "$0")/nl2bash.sh" "$INSTALL_DIR/nl2bash.sh"
        else
            echo -e "${RED}Fatal: Could not find nl2bash.sh locally either.${NC}"
            exit 1
        fi
    fi
    chmod +x "$INSTALL_DIR/nl2bash.sh"
    
    echo "Downloading .version..."
    curl -fsSL "$REPO_URL/.version" -o "$INSTALL_DIR/.version" 2>/dev/null || true
    if [ ! -s "$INSTALL_DIR/.version" ] && [ -f "$(dirname "$0")/.version" ]; then
        cp "$(dirname "$0")/.version" "$INSTALL_DIR/.version"
    fi

    # Check for curl and jq
    if ! command -v jq >/dev/null 2>&1; then
        echo -e "\n${RED}Warning: 'jq' is not installed. NL2Bash requires 'jq'.${NC}"
        if [ -f /etc/debian_version ] || [ -f /etc/lsb-release ]; then
            echo "Hint: sudo apt install jq"
        elif [ "$(uname)" = "Darwin" ]; then
            echo "Hint: brew install jq"
        fi
        echo ""
    fi

    echo "Patching $TARGET_RC..."
    if ! grep -q "source $INSTALL_DIR/nl2bash.sh" "$TARGET_RC" 2>/dev/null; then
        echo -e "\n# nl2bash" >> "$TARGET_RC"
        echo "source $INSTALL_DIR/nl2bash.sh" >> "$TARGET_RC"
    else
        echo "Source line already exists in $TARGET_RC."
    fi
    
    # Save script path for the future if it's not setup-only
    cp "$0" "$INSTALL_DIR/install.sh"
    chmod +x "$INSTALL_DIR/install.sh"
fi

# Configuration Wizard
if [ -f "$CONFIG_FILE" ]; then
    source "$CONFIG_FILE" 2>/dev/null || true
fi

echo -e "\nChoose your AI provider:"
echo "  1) OpenRouter  (access many models with one key)"
echo "  2) Anthropic   (Claude models directly)"
echo "  3) OpenAI      (GPT models directly)"

# Default is openrouter
curr_provider_index=1
if [ "${NL2BASH_PROVIDER}" = "anthropic" ]; then curr_provider_index=2; fi
if [ "${NL2BASH_PROVIDER}" = "openai" ]; then curr_provider_index=3; fi

read -r -p "Enter choice [$curr_provider_index]: " provider_choice
provider_choice=${provider_choice:-$curr_provider_index}

PROVIDER="openrouter"
if [ "$provider_choice" = "2" ]; then PROVIDER="anthropic"; fi
if [ "$provider_choice" = "3" ]; then PROVIDER="openai"; fi

# Extract currently configured key or leave empty
curr_key="${NL2BASH_API_KEY}"
if [ -n "$curr_key" ]; then
    echo -e "\nAn API key is already configured. Press Enter to keep it, or type a new one."
    read -r -s -p "Enter your API key [***]: " API_KEY
    API_KEY=${API_KEY:-$curr_key}
else
    echo -e "\nEnter your API key:"
    read -r -s API_KEY
fi
echo ""

echo -e "\nChoose a default model (leave blank for default):"
if [ "$PROVIDER" = "openrouter" ]; then
    echo "  Suggested for OpenRouter:"
    echo "    minimax/minimax-m2.5:free        — free tier, fast"
    echo "    openai/gpt-4o-mini               — low cost, high quality"
    echo "    anthropic/claude-3-5-haiku       — very fast, strong bash knowledge"
    default_model="minimax/minimax-m2.5:free"
elif [ "$PROVIDER" = "anthropic" ]; then
    echo "  Suggested for Anthropic:"
    echo "    claude-3-5-haiku-20241022"
    echo "    claude-3-5-sonnet-20241022"
    default_model="claude-3-5-haiku-20241022"
elif [ "$PROVIDER" = "openai" ]; then
    echo "  Suggested for OpenAI:"
    echo "    gpt-4o-mini"
    echo "    gpt-4o"
    default_model="gpt-4o-mini"
fi

curr_model="${NL2BASH_MODEL:-$default_model}"
read -r -p "Enter model [$curr_model]: " MODEL
MODEL=${MODEL:-$curr_model}

curr_keybind="${NL2BASH_KEYBIND:-\C-g}"
echo -e "\nChoose keybind (default Ctrl+G — enter as \C-g, or \C-x\C-a to avoid zsh send-break conflict):"
read -r -p "Enter keybind [$curr_keybind]: " KEYBIND
KEYBIND=${KEYBIND:-$curr_keybind}

curr_context="${NL2BASH_CONTEXT:-0}"
curr_context_display="N"
if [ "$curr_context" = "1" ]; then curr_context_display="y"; fi
echo -e "\nEnable shell context enrichment? (includes \$PWD and recent history in queries)"
read -r -p "Enable? [y/N] [$curr_context_display]: " CONTEXT_YN
CONTEXT_YN=${CONTEXT_YN:-$curr_context_display}

CONTEXT="0"
if [[ "$CONTEXT_YN" =~ ^[Yy] ]]; then
    CONTEXT="1"
fi

curr_context_lines="${NL2BASH_CONTEXT_LINES:-10}"
CONTEXT_LINES=$curr_context_lines

# Validate key
echo -e "\nTesting your API key..."
TEST_ENDPOINT=""
TEST_HEADER_AUTH=""
TEST_HEADER_EXTRA=""
TEST_PAYLOAD=""

if [ "$PROVIDER" = "openrouter" ]; then
    TEST_ENDPOINT="https://openrouter.ai/api/v1/chat/completions"
    TEST_HEADER_AUTH="Authorization: Bearer $API_KEY"
    TEST_PAYLOAD=$(jq -n '{model: "minimax/minimax-m2.5:free", messages: [{role: "user", content: "hello"}]}')
elif [ "$PROVIDER" = "openai" ]; then
    TEST_ENDPOINT="https://api.openai.com/v1/chat/completions"
    TEST_HEADER_AUTH="Authorization: Bearer $API_KEY"
    TEST_PAYLOAD=$(jq -n '{model: "gpt-4o-mini", messages: [{role: "user", content: "hello"}]}')
elif [ "$PROVIDER" = "anthropic" ]; then
    TEST_ENDPOINT="https://api.anthropic.com/v1/messages"
    TEST_HEADER_AUTH="x-api-key: $API_KEY"
    TEST_HEADER_EXTRA="anthropic-version: 2023-06-01"
    TEST_PAYLOAD=$(jq -n '{model: "claude-3-5-haiku-20241022", max_tokens: 10, messages: [{role: "user", content: "hello"}]}')
fi

temp_body=$(mktemp)
if [ -n "$TEST_HEADER_EXTRA" ]; then
    http_code=$(curl -s -w "%{http_code}" -X POST \
        -H "$TEST_HEADER_AUTH" -H "$TEST_HEADER_EXTRA" \
        -H "HTTP-Referer: https://github.com/efobi-dev/nl2bash" \
        -H "Content-Type: application/json" \
        -d "$TEST_PAYLOAD" "$TEST_ENDPOINT" -o "$temp_body")
else
    http_code=$(curl -s -w "%{http_code}" -X POST \
        -H "$TEST_HEADER_AUTH" \
        -H "HTTP-Referer: https://github.com/efobi-dev/nl2bash" \
        -H "Content-Type: application/json" \
        -d "$TEST_PAYLOAD" "$TEST_ENDPOINT" -o "$temp_body")
fi
rm -f "$temp_body"

if [ "$http_code" = "200" ]; then
    echo -e "${GREEN}✓ API key is valid.${NC}"
else
    echo -e "${RED}✗ API key validation failed (HTTP $http_code). Attempting to continue anyway, but it may not work.${NC}"
fi

cat << EOF > "$CONFIG_FILE"
# nl2bash configuration — generated by setup wizard
# Edit manually or run: nl2bash --config

NL2BASH_PROVIDER="$PROVIDER"
NL2BASH_API_KEY="$API_KEY"
NL2BASH_MODEL="$MODEL"
NL2BASH_KEYBIND="${KEYBIND//\\/\\\\}"
NL2BASH_CONTEXT="$CONTEXT"
NL2BASH_CONTEXT_LINES="$CONTEXT_LINES"
EOF
chmod 600 "$CONFIG_FILE"

echo -e "\n${GREEN}Setup complete! Config saved to $CONFIG_FILE (permissions: 600)${NC}"

if [ "$1" != "--setup-only" ]; then
    echo -e "Run:  ${BLUE}source $TARGET_RC${NC}"
    echo "Then type something at your prompt and press $KEYBIND."
fi
