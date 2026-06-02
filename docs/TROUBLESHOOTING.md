# Troubleshooting

## Claude Code still shows Sonnet

This is expected. The launcher uses an Anthropic-looking compatibility alias.

The real model is selected by:

```text
http://127.0.0.1:8787/zen/<model>
```

Check OpenCode Zen usage history to confirm the real model.

---

## Add or remove outdated models

Use the launcher menu:

```text
A. Add custom model
R. Remove model
E. Enable/disable model
```

Or edit:

```text
config\models.json
```

---

## Update model list from GitHub

Create:

```text
config\models-source-url.txt
```

Put a raw JSON URL inside, for example:

```text
https://raw.githubusercontent.com/YOUR_USERNAME/YOUR_REPOSITORY_NAME/main/config/models.json
```

Then use menu option:

```text
U. Update models from GitHub/raw URL
```

---

## OpenCode API model fetch fails

The `F. Try fetch models from OpenCode Zen API` option is experimental.

If it fails, use manual model management or GitHub/raw JSON update instead.

---

## PowerShell scripts are blocked

The CMD menu runs PowerShell with:

```powershell
-ExecutionPolicy Bypass
```

If you run scripts manually, use:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

---

## Claude opens in the wrong folder

Use menu option:

```text
P. Change project path
```

Or edit:

```text
config\project-path.txt
```

---

## Change permission mode

Use menu option:

```text
M. Change permission mode
```

---

## Port 8787 is already in use

The launcher tries to stop old processes using port `8787`.

You can also use:

```text
S. Stop local proxy
```

---

## Missing Git, Node, npm, or Claude Code

Check:

```powershell
git --version
node --version
npm --version
claude --version
```

Install Claude Code CLI:

```powershell
npm install -g @anthropic-ai/claude-code
```

---

## Missing or invalid API key

Use menu option:

```text
K. Change API key
```

The real key is stored in:

```text
secrets\opencode-zen-api-key.txt
```

This file is ignored by Git.
