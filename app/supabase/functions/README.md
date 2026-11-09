# UniServe Edge Functions

## generate-ai-draft

Authenticated Student calls only. The function verifies that the caller owns
the source direct message, anonymizes common identifiers, loads the configured
model and prompt, requests structured JSON from Gemini, and replaces the Mock
fallback draft. It never sends a direct message.

Required production secret:

```text
GEMINI_API_KEY
```

Deploy the function with the Dashboard's legacy **Verify JWT** switch disabled.
The handler validates the caller's Supabase Auth JWT itself, and uses the
project's injected secret key only for the minimum database operations granted
by Migration 15. Never commit `.env` files or model keys.

