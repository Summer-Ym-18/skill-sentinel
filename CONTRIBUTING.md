# Contributing to Skill Sentinel

Thank you for helping make AI-plugin security checks more reliable.

## Before opening a pull request

1. Keep changes focused and explain the security impact.
2. Do not add home-grown detection signatures or silently enable cloud/LLM analysis.
3. Do not commit reports, runtime data, tokens, `.env` files, cookies, or raw scanner output.
4. Run the full local test suite:

```powershell
powershell -ExecutionPolicy Bypass -File .\tests\Run-Tests.ps1 -Case All
```

## Good first contributions

- Reproducible Windows compatibility fixes.
- Better report sanitization.
- Tests for an observed regression.
- Documentation improvements that make safe operation clearer.

For a security issue, do not open a public issue. Follow [SECURITY.md](SECURITY.md).
