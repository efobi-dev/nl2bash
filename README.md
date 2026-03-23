# NL2Bash

A shell function (bash/zsh) that intercepts natural language typed at the terminal prompt, calls the OpenRouter AI API to translate it into a valid bash command, surfaces the result for user review, and optionally executes it.

## Features
- Press `Ctrl+G` (or your custom bind) to translate the current line into a bash command
- Inline translation: does not automatically execute; you must press Enter to run
- Configurable model (defaults to `openai/gpt-4o-mini`)
- Context enrichment: optionally include `$PWD` and history in the query
- Works flawlessly on bash and zsh

## Quick Start

### Installation

Clone the repo and run the install helper:
```bash
git clone https://github.com/nl2bash/nl2bash.git
cd nl2bash
chmod +x install.sh
./install.sh
```

Alternatively, you can manually add this to your `~/.bashrc` or `~/.zshrc`:
```bash
export OPENROUTER_API_KEY="sk-or-..."
source /path/to/nl2bash/nl2bash.sh
```

### Dependencies

Requires `curl` and `jq`. On Ubuntu/Debian:
```bash
sudo apt install curl jq
```
On macOS:
```bash
brew install jq
```

## Configuration

Set the follow variables in your shell config (e.g. `~/.bashrc`):

| Variable | Description | Default |
|----------|-------------|---------|
| `OPENROUTER_API_KEY` | **Required.** Your API key from OpenRouter. | `None` |
| `NL2BASH_MODEL` | The model ID to use for API calls. | `openai/gpt-4o-mini` |
| `NL2BASH_KEYBIND` | The keybind to trigger translation. | `\C-g` |
| `NL2BASH_CONTEXT` | Set to `1` to include PWD and recent history. | `0` |
| `NL2BASH_CONTEXT_LINES`| How many history entries to include. | `10` |

### Recommended Models

| Model | Cost | Speed | Quality | Notes |
|-------|------|-------|---------|-------|
| `openai/gpt-4o-mini` | Very Low | Fast | High | Best default |
| `anthropic/claude-3-5-haiku` | Low | Very Fast| High | Excellent bash knowledge |
| `meta-llama/llama-3.1-8b-instruct` | Very Low| Fast | Medium | Good for simple queries |
| `anthropic/claude-3-5-sonnet` | High | Medium| Very High | For complex operations |

## Usage
Type what you want to do:
```
list 5 largest files in this directory
```
Press `Ctrl+G`. It replaces your line buffer with:
```bash
ls -lS | head -n 5
```
Review the command. If you like it, press **Enter**.

> **Security Note:** ALWAYS review AI-generated commands before executing. AI models can hallucinate destructive flags.

### Tooling Commands
- `nl2bash --install` - Print the installation snippet.
- `nl2bash --test <query>` - Send a test query to the API without modifying your buffer.
- `nl2bash --model list` - List available models via OpenRouter.
