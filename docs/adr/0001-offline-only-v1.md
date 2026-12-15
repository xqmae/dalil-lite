# Offline-only v1 (defer Cloud AI and backend)

Dalil Lite v1 is strictly an offline accessible Arabic/English PDF and on-device OCR reader with zero network permissions and no backend. The previously planned Cloud Study Assistant, Google Sign-In, and FastAPI proxy are deferred to v2 so v1 focuses entirely on core screen-reader ergonomics (NVDA and TalkBack) and offline OCR without carrying cloud auth, quotas, or server hosting.

## Considered Options

- **Keep developer-paid Cloud AI proxy in v1**: Forces FastAPI hosting, 3 Google OAuth clients, spend caps, account tombstones, and ~42% of the roadmap before NVDA reading or OCR are proven.
- **Client-side AI (local Ollama / user-supplied key) in v1**: Removes the server, but still splits product focus and adds setup friction for non-technical blind readers.

## Consequences

- Android builds omit `android.permission.INTERNET`; zero document bytes or metadata leave the device.
- No `backend/`, `app/lib/cloud/`, OAuth clients, cloud conversation tables, or embedded-image figure extraction exist in v1.
- Re-introducing AI study features in v2 starts from a clean seam after offline reading and OCR are validated.
