#!/usr/bin/env bash

# nl2bash - Natural Language to Bash Shell Function
# https://github.com/efobi-dev/nl2bash

_NL2BASH_SYSTEM_PROMPT="You are a bash command generator. Convert the user's natural language input into a single, valid bash command. Output ONLY the command — no explanation, no markdown formatting, no code fences, no newlines. If the input is ambiguous, pick the most common interpretation."
_NL2BASH_DEFAULT_MODEL="minimax/minimax-m2.5:free"
_NL2BASH_DEFAULT_PROVIDER="openrouter"

_nl2bash_load_config() {
    # Defaults
    _NL2BASH_PROVIDER="${NL2BASH_PROVIDER:-$_NL2BASH_DEFAULT_PROVIDER}"
    _NL2BASH_API_KEY="${NL2BASH_API_KEY:-}"
    _NL2BASH_MODEL="${NL2BASH_MODEL:-$_NL2BASH_DEFAULT_MODEL}"
    _NL2BASH_KEYBIND="${NL2BASH_KEYBIND:-\C-g}"
    _NL2BASH_CONTEXT="${NL2BASH_CONTEXT:-0}"
    _NL2BASH_CONTEXT_LINES="${NL2BASH_CONTEXT_LINES:-10}"

    if [ -f "$HOME/.nl2bashrc" ]; then
        # Check permissions and read line by line securely
        while IFS= read -r line || [ -n "$line" ]; do
            # Skip comments and empty lines
            [[ "$line" =~ ^#.*$ ]] && continue
            [[ -z "$line" ]] && continue
            
            # Extract key and value safely without eval or source
            if [[ "$line" =~ ^([A-Za-z0-9_]+)=\"?(.*)\"?$ ]]; then
                local k="${BASH_REMATCH[1]}"
                local v="${BASH_REMATCH[2]}"
                # Remove trailing quotes if present
                v="${v%\"}"
                v="${v#\"}"
                
                # Only overwrite if env var is empty
                case "$k" in
                    NL2BASH_PROVIDER) [ -z "${NL2BASH_PROVIDER:-}" ] && _NL2BASH_PROVIDER="$v" ;;
                    NL2BASH_API_KEY) [ -z "${NL2BASH_API_KEY:-}" ] && _NL2BASH_API_KEY="$v" ;;
                    NL2BASH_MODEL) [ -z "${NL2BASH_MODEL:-}" ] && _NL2BASH_MODEL="$v" ;;
                    NL2BASH_KEYBIND) [ -z "${NL2BASH_KEYBIND:-}" ] && _NL2BASH_KEYBIND="$v" ;;
                    NL2BASH_CONTEXT) [ -z "${NL2BASH_CONTEXT:-}" ] && _NL2BASH_CONTEXT="$v" ;;
                    NL2BASH_CONTEXT_LINES) [ -z "${NL2BASH_CONTEXT_LINES:-}" ] && _NL2BASH_CONTEXT_LINES="$v" ;;
                esac
            fi
        done < "$HOME/.nl2bashrc"
    else
        # Only show this once per session
        if [ -z "$_NL2BASH_SETUP_WARNED" ] && [ -t 0 ] && [ -t 1 ]; then
            echo -e "\n[nl2bash] Welcome! Run \`nl2bash --setup\` to configure your API key and preferences." >&2
            export _NL2BASH_SETUP_WARNED=1
        fi
    fi
}

_nl2bash_check_deps() {
    if ! command -v curl >/dev/null 2>&1; then
        echo -e "\n[nl2bash] 'curl' not found. Please install it." >&2
        return 1
    fi
    if ! command -v jq >/dev/null 2>&1; then
        if [ -f /etc/debian_version ] || [ -f /etc/lsb-release ]; then
            echo -e "\n[nl2bash] 'jq' not found. Install: sudo apt install jq" >&2
        elif [ "$(uname)" = "Darwin" ]; then
            echo -e "\n[nl2bash] 'jq' not found. Install: brew install jq" >&2
        else
            echo -e "\n[nl2bash] 'jq' not found. Install from: https://jqlang.github.io/jq/download/" >&2
        fi
        return 1
    fi
    _nl2bash_load_config
    if [ -z "$_NL2BASH_API_KEY" ]; then
        echo -e "\n[nl2bash] No API key configured. Run: nl2bash --setup" >&2
        return 1
    fi
    return 0
}

_nl2bash_call_api() {
    local query="$1"
    
    local provider="$_NL2BASH_PROVIDER"
    local model="$_NL2BASH_MODEL"
    local system_prompt="$_NL2BASH_SYSTEM_PROMPT"
    local api_key="$_NL2BASH_API_KEY"
    
    local endpoint=""
    local auth_header=""
    local extra_header=""
    local json_payload=""
    
    if [ "$provider" = "openrouter" ] || [ "$provider" = "openai" ]; then
        if [ "$provider" = "openrouter" ]; then
            endpoint="https://openrouter.ai/api/v1/chat/completions"
        else
            endpoint="https://api.openai.com/v1/chat/completions"
        fi
        auth_header="Authorization: Bearer $api_key"
        json_payload=$(jq -n --arg model "$model" --arg system "$system_prompt" --arg query "$query" \
            '{model: $model, messages: [{role: "system", content: $system}, {role: "user", content: $query}]}')
    elif [ "$provider" = "anthropic" ]; then
        endpoint="https://api.anthropic.com/v1/messages"
        auth_header="x-api-key: $api_key"
        extra_header="anthropic-version: 2023-06-01"
        json_payload=$(jq -n --arg model "$model" --arg system "$system_prompt" --arg query "$query" \
            '{model: $model, max_tokens: 1024, system: $system, messages: [{role: "user", content: $query}]}')
    else
        echo -ne "\n[nl2bash] Unknown provider '$provider'. Supported: openrouter, anthropic, openai\n" >&2
        return 1
    fi
    
    local temp_body
    temp_body=$(mktemp)
    
    local http_code
    if [ -n "$extra_header" ]; then
        http_code=$(curl -s -w "%{http_code}" -X POST \
            -H "$auth_header" -H "$extra_header" \
            -H "HTTP-Referer: https://github.com/efobi-dev/nl2bash" \
            -H "Content-Type: application/json" \
            -d "$json_payload" "$endpoint" -o "$temp_body")
    else
        http_code=$(curl -s -w "%{http_code}" -X POST \
            -H "$auth_header" \
            -H "HTTP-Referer: https://github.com/efobi-dev/nl2bash" \
            -H "Content-Type: application/json" \
            -d "$json_payload" "$endpoint" -o "$temp_body")
    fi
    
    if grep -q "Rate limit" "$temp_body" 2>/dev/null || [ "$http_code" = "429" ]; then
        echo -ne "\n[nl2bash] API error (429 Rate limited). Try again shortly.\n" >&2
        rm -f "$temp_body"
        return 1
    elif [ "$http_code" = "401" ]; then
        echo -ne "\n[nl2bash] API error (401). Check your key in ~/.nl2bashrc\n" >&2
        rm -f "$temp_body"
        return 1
    elif [ "$http_code" -ne 200 ]; then
        echo -ne "\n[nl2bash] API error ($http_code). \n" >&2
        rm -f "$temp_body"
        return 1
    fi
    
    local command=""
    if [ "$provider" = "openrouter" ] || [ "$provider" = "openai" ]; then
        command=$(jq -r '.choices[0].message.content // empty' < "$temp_body")
    elif [ "$provider" = "anthropic" ]; then
        command=$(jq -r '.content[0].text // empty' < "$temp_body")
    fi
    rm -f "$temp_body"
    
    if [ -z "$command" ] || [ "$command" = "null" ]; then
        echo -ne "\n[nl2bash] API returned empty response. Try a different model.\n" >&2
        return 1
    fi
    
    echo -n "$command"
    return 0
}

_nl2bash_invoke() {
    local query="$1"
    
    local piped_content=""
    if [ ! -t 0 ]; then
        piped_content=$(head -c 2000)
    fi
    
    if [ "$_NL2BASH_CONTEXT" = "1" ]; then
        local context="Current directory: $PWD"
        local history_lines="${_NL2BASH_CONTEXT_LINES:-10}"
        local recent_history=""
        if [ -n "${ZSH_VERSION:-}" ]; then
            recent_history=$(fc -l -$history_lines 2>/dev/null | sed 's/^[ \t]*[0-9*]*[ \t]*//')
        elif [ -n "${BASH_VERSION:-}" ]; then
            recent_history=$(history $history_lines | sed 's/^[ \t]*[0-9*]*[ \t]*//')
        fi
        if [ -n "$recent_history" ]; then
            context="$context\nRecent commands:\n$recent_history"
        fi
        query="Context:\n$context\n\nTask: $query"
    fi
    
    if [ -n "$piped_content" ]; then
        query="$query\n\nPiped input:\n$piped_content"
        if [ ${#piped_content} -ge 2000 ]; then
            query="$query\n(Note: piped input was truncated to 2000 chars)"
        fi
    fi
    
    _nl2bash_call_api "$query"
}

_nl2bash_zsh_widget() {
    local orig_buffer="$BUFFER"
    if [ -z "$orig_buffer" ]; then return 0; fi

    _nl2bash_check_deps || { zle -I; return 1; }
    
    zle -R "[thinking…] $orig_buffer"
    
    local stderr_tmp
    stderr_tmp=$(mktemp)
    
    trap 'BUFFER="$orig_buffer"; zle -R; rm -f "$stderr_tmp"; return 1' INT

    local cmd
    cmd=$(_nl2bash_invoke "$orig_buffer" </dev/tty 2> "$stderr_tmp")
    local ret=$?

    trap - INT
    
    if [ $ret -eq 0 ]; then
        BUFFER="$cmd"
        CURSOR=${#BUFFER}
    else
        BUFFER="$orig_buffer"
        if [ -s "$stderr_tmp" ]; then
            zle -I
            cat "$stderr_tmp" >&2
        fi
    fi
    rm -f "$stderr_tmp"
    zle -R
}

_nl2bash_bash_bind() {
    local orig_line="$READLINE_LINE"
    local orig_point="$READLINE_POINT"
    if [ -z "$orig_line" ]; then return 0; fi

    local stderr_tmp
    stderr_tmp=$(mktemp)

    if ! _nl2bash_check_deps 2> "$stderr_tmp"; then
        cat "$stderr_tmp" >&2
        rm -f "$stderr_tmp"
        return 1
    fi
    
    echo -ne "\r\e[K[thinking...] $orig_line" >&2
    
    trap 'READLINE_LINE="$orig_line"; READLINE_POINT="$orig_point"; echo -ne "\r\e[K" >&2; rm -f "$stderr_tmp"; return 1' INT

    local cmd
    cmd=$(_nl2bash_invoke "$orig_line" </dev/tty 2> "$stderr_tmp")
    local ret=$?
    
    trap - INT

    echo -ne "\r\e[K" >&2

    if [ $ret -eq 0 ]; then
        READLINE_LINE="$cmd"
        READLINE_POINT=${#READLINE_LINE}
    else
        READLINE_LINE="$orig_line"
        READLINE_POINT="$orig_point"
        if [ -s "$stderr_tmp" ]; then
            cat "$stderr_tmp" >&2
            echo "" >&2
        fi
    fi
    rm -f "$stderr_tmp"
}

nl2bash() {
    case "$1" in
        --setup)
            if [ -f "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/install.sh" ]; then
                "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/install.sh" --setup-only
            elif [ -f "$HOME/.nl2bash/install.sh" ]; then
                "$HOME/.nl2bash/install.sh" --setup-only
            else
                bash -c "$(curl -fsSL https://raw.githubusercontent.com/efobi-dev/nl2bash/main/install.sh)" "" --setup-only
            fi
            ;;
        --config)
            if [ ! -f "$HOME/.nl2bashrc" ]; then
                echo -e "NL2BASH_PROVIDER=\"openrouter\"\nNL2BASH_API_KEY=\"\"\nNL2BASH_MODEL=\"minimax/minimax-m2.5:free\"\nNL2BASH_KEYBIND=\"\\C-g\"\nNL2BASH_CONTEXT=\"0\"\nNL2BASH_CONTEXT_LINES=\"10\"" > "$HOME/.nl2bashrc"
                chmod 600 "$HOME/.nl2bashrc"
            fi
            ${EDITOR:-nano} "$HOME/.nl2bashrc"
            ;;
        --test)
            shift
            if [ -z "$1" ]; then
                echo "Usage: nl2bash --test <query>"
                return 1
            fi
            _nl2bash_check_deps || return 1
            echo -e "Testing query: $*\n"
            _nl2bash_invoke "$*"
            echo ""
            ;;
        --models)
            _nl2bash_load_config
            local provider="$_NL2BASH_PROVIDER"
            if [ "$provider" = "openrouter" ]; then
                echo "Fetching models from OpenRouter..."
                curl -s https://openrouter.ai/api/v1/models | jq -r '.data[].id' | sort
            elif [ "$provider" = "anthropic" ]; then
                echo "Anthropic models:"
                echo "claude-3-5-sonnet-latest"
                echo "claude-3-5-haiku-latest"
                echo "claude-3-opus-latest"
            elif [ "$provider" = "openai" ]; then
                echo "OpenAI models:"
                echo "gpt-4o"
                echo "gpt-4o-mini"
                echo "o1-preview"
                echo "o1-mini"
            fi
            ;;
        --version)
            if [ -f "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/.version" ]; then
                cat "$(dirname "${BASH_SOURCE[0]:-${(%):-%x}}")/.version"
            elif [ -f "$HOME/.nl2bash/.version" ]; then
                cat "$HOME/.nl2bash/.version"
            else
                echo "Version info not found. (v1.1)"
            fi
            ;;
        *)
            if [ ! -t 0 ] && [ -n "$1" ]; then
                _nl2bash_check_deps || return 1
                _nl2bash_invoke "$*"
                echo ""
            else
                echo "Usage: nl2bash [--setup | --config | --test <query> | --models | --version]"
                echo "       Or pipe content: cat file.log | nl2bash \"what's wrong?\""
            fi
            ;;
    esac
}

_nl2bash_setup() {
    _nl2bash_load_config
    if [ -n "${ZSH_VERSION:-}" ]; then
        zle -N _nl2bash_zsh_widget
        bindkey "$_NL2BASH_KEYBIND" _nl2bash_zsh_widget
    elif [ -n "${BASH_VERSION:-}" ]; then
        bind -x "\"$_NL2BASH_KEYBIND\": _nl2bash_bash_bind" 2>/dev/null || true
    fi
}

_nl2bash_setup
