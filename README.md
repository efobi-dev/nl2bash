# NL2Bash

A dependency-light shell function (bash/zsh) that translates natural language typed at the terminal prompt into a valid bash command using the AI provider of your choice (OpenRouter, Anthropic, or OpenAI). It surfaces the result for your review and optionally executes it.

## Features
- **Inline translation**: Replaces your typed query with the bash command directly in the input buffer.
- **Safety first**: NEVER executes a command automatically. You must press Enter to run it.
- **Multi-provider**: Supports OpenRouter, Anthropic, and OpenAI as first-class providers.
- **Context enrichment**: Optionally includes your current directory and command history.
- **Stdin piping**: Pipe file contents or command output into `nl2bash` to give the AI context.
- **Lightweight**: Requires only `curl` and `jq`. No NodeJS, Python, or Go binaries needed.

## Quick Start

### Installation

Install NL2Bash with a single one-liner that includes an interactive setup wizard:
```bash
curl -fsSL https://raw.githubusercontent.com/efobi-dev/nl2bash/main/install.sh | bash
```

The setup wizard will ask for your preferred AI provider, API key, model, and keybind. 
Once installed, restart your shell or run `source ~/.bashrc` (or `source ~/.zshrc`).

### Dependencies

Requires `curl` and `jq`.
- Ubuntu/Debian: `sudo apt install curl jq`
- macOS: `brew install jq`

## Usage

### Keybind Mode

Type what you want to do at the prompt:
```text
delete all .DS_Store files recursively
```
Press your configured keybind (default **`Ctrl+G`**). A `[thinking…]` indicator will appear, and the buffer will be replaced with:
```bash
find . -name ".DS_Store" -type f -delete
```
Review the command. Press **Enter** to run it, or modify it as needed.

> **Note for Zsh users**: By default, `Ctrl+G` is mapped to `send-break` in zsh. During setup, you can choose an alternative keybind (like `\C-x\C-a`) to avoid conflicts.

> **Security Note:** ALWAYS review AI-generated commands before executing. AI models can hallucinate destructive flags.

### Piped Context Mode

You can pipe text into `nl2bash` to give the AI context about errors or file structures:
```bash
cat error.log | nl2bash "what does this error mean and how do I fix it?"
```
Or use command output:
```bash
docker ps | nl2bash "stop all containers that exited with an error"
```

### Tooling Commands

- `nl2bash --setup` : Re-run the interactive setup wizard.
- `nl2bash --config` : Open your `~/.nl2bashrc` configuration file in your editor.
- `nl2bash --test "<query>"` : Send a test query to the API without modifying your buffer.
- `nl2bash --models` : List available models for your currently configured provider.
- `nl2bash --version` : Print the installed version.

## Configuration

Your configuration is stored in `~/.nl2bashrc` with strict permissions (`600`).
You can edit it manually or run `nl2bash --config`. Environment variables override config values at runtime.

| Variable | Description | Default |
|----------|-------------|---------|
| `NL2BASH_PROVIDER` | AI provider (`openrouter`, `anthropic`, `openai`). | `openrouter` |
| `NL2BASH_API_KEY` | Your API key for the selected provider. | *(Required)* |
| `NL2BASH_MODEL` | The model ID to use for API calls. | `minimax/minimax-m2.5:free` |
| `NL2BASH_KEYBIND` | The keybind to trigger translation. | `\C-g` |
| `NL2BASH_CONTEXT` | Set to `1` to include `$PWD` and recent history. | `0` |
| `NL2BASH_CONTEXT_LINES`| How many history entries to include. | `10` |

### Recommended Models

We support free, low-cost, and high-quality models across providers:

| Provider | Model | Cost | Speed | Quality | Notes |
|----------|-------|------|-------|---------|-------|
| **OpenRouter** | `minimax/minimax-m2.5:free` | Free | Fast | Medium | Great free default |
| **OpenRouter** | `openai/gpt-4o-mini` | Very Low | Fast | High | Strong general logic |
| **Anthropic** | `claude-3-5-haiku-20241022` | Low | Very Fast| High | Exceptional bash/unix skills |
| **Anthropic** | `claude-3-5-sonnet-20241022`| High | Medium | Very High | For complex multi-step pipelines |
| **OpenAI** | `gpt-4o` | High | Medium | Very High | Excellent reasoning |
