#!/usr/bin/env bash

# nl2bash - Natural Language to Bash Shell Function
# https://github.com/nl2bash

# Environment variable contract:
# OPENROUTER_API_KEY (required): OpenRouter API Key
# NL2BASH_MODEL (optional): Model to use (default: openai/gpt-4o-mini)
# NL2BASH_KEYBIND (optional): Keybinding to trigger (default: \C-g)
# NL2BASH_CONTEXT (optional): Set to 1 to include shell context (default: 0)
# NL2BASH_CONTEXT_LINES (optional): Number of history lines to include (default: 10)

_NL2BASH_SYSTEM_PROMPT="You are a bash command generator. Convert the user's natural language input into a single, valid bash command. Output ONLY the command — no explanation, no markdown formatting, no code fences, no newlines. If the input is ambiguous, pick the most common interpretation."

_nl2bash_check_deps() {
    if ! command -v curl >/dev/null 2>&1; then
        echo -e "\n[nl2bash] Required dependency 'curl' not found." >&2
        return 1
    fi
    if ! command -v jq >/dev/null 2>&1; then
        echo -e "\n[nl2bash] Required dependency 'jq' not found. Install it and retry." >&2
        return 1
    fi
    if [ -z "${OPENROUTER_API_KEY:-}" ]; then
        echo -e "\n[nl2bash] OPENROUTER_API_KEY not set. Run: export OPENROUTER_API_KEY=your_key" >&2
        return 1
    fi
    return 0
}

_nl2bash_call_api() {
    local prompt="$1"
    local model="${NL2BASH_MODEL:-openai/gpt-4o-mini}"
    
    # Construct JSON payload
    local json_payload
    json_payload=$(jq -n \
        --arg prompt "$prompt" \
        --arg model "$model" \
        --arg system "$_NL2BASH_SYSTEM_PROMPT" \
        '{
            model: $model,
            messages: [
                { role: "system", content: $system },
                { role: "user", content: $prompt }
            ]
        }')

    # Send API request, save HTTP code and body separately
    local temp_body
    temp_body=$(mktemp)
    
    local http_code
    http_code=$(curl -s -w "%{http_code}" -X POST \
        -H "Authorization: Bearer ${OPENROUTER_API_KEY:-}" \
        -H "HTTP-Referer: https://github.com/nl2bash" \
        -H "Content-Type: application/json" \
        -d "$json_payload" \
        "https://openrouter.ai/api/v1/chat/completions" \
        -o "$temp_body")

    if [ "$http_code" -ne 200 ]; then
        echo -ne "\n[nl2bash] API error ($http_code). Check your key.\n" >&2
        rm -f "$temp_body"
        return 1
    fi

    # Parse response
    local command
    command=$(jq -r '.choices[0].message.content // empty' < "$temp_body")
    rm -f "$temp_body"

    if [ -z "$command" ] || [ "$command" = "null" ]; then
        echo -ne "\n[nl2bash] API error (empty response).\n" >&2
        return 1
    fi

    # Return command via stdout
    echo -n "$command"
    return 0
}

_nl2bash_invoke() {
    local query="$1"

    # Context enrichment (Phase 5)
    if [ "${NL2BASH_CONTEXT:-0}" = "1" ]; then
        local context="Current directory: $PWD"
        local history_lines="${NL2BASH_CONTEXT_LINES:-10}"
        
        # Grab history depending on shell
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

    _nl2bash_call_api "$query"
}

_nl2bash_zsh_widget() {
    local orig_buffer="$BUFFER"
    if [ -z "$orig_buffer" ]; then return 0; fi

    _nl2bash_check_deps || { zle -I; return 1; }
    
    # Phase 4: loading indicator
    zle -R "[thinking…] $orig_buffer"
    
    local stderr_tmp
    stderr_tmp=$(mktemp)
    
    local cmd
    cmd=$(_nl2bash_invoke "$orig_buffer" 2> "$stderr_tmp")
    local ret=$?
    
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
    
    # Phase 4: loading indicator inline
    echo -ne "\r\e[K[thinking...] $orig_line" >&2
    
    local cmd
    cmd=$(_nl2bash_invoke "$orig_line" 2> "$stderr_tmp")
    local ret=$?
    
    # Clear thinking indicator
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
        --install)
            local script_dir
            if [ -n "${BASH_VERSION:-}" ]; then
                script_dir="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
            elif [ -n "${ZSH_VERSION:-}" ]; then
                script_dir="$( cd "$( dirname "${(%):-%x}" )" &> /dev/null && pwd )"
            else
                script_dir="$PWD"
            fi
            
            echo "Add this to your ~/.bashrc or ~/.zshrc:"
            echo ""
            echo "export OPENROUTER_API_KEY=\"your_key_here\""
            echo "source \"$script_dir/nl2bash.sh\""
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
        --model)
            if [ "$2" = "list" ] || [ "$2" = "" ]; then
                _nl2bash_check_deps || return 1
                echo "Fetching models from OpenRouter..."
                curl -s https://openrouter.ai/api/v1/models | jq -r '.data[].id' | sort
            else
                echo "Usage: nl2bash --model list"
            fi
            ;;
        *)
            echo "Usage: nl2bash [--install | --test <query> | --model list]"
            ;;
    esac
}

_nl2bash_setup() {
    local keybind="${NL2BASH_KEYBIND:-\C-g}"
    if [ -n "${ZSH_VERSION:-}" ]; then
        zle -N _nl2bash_zsh_widget
        bindkey "$keybind" _nl2bash_zsh_widget
    elif [ -n "${BASH_VERSION:-}" ]; then
        # bind -x requires a specific format in bash
        bind -x "\"$keybind\": _nl2bash_bash_bind" 2>/dev/null || true
    fi
}

_nl2bash_setup
