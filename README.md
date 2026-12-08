# openisle gold trace examples

<!-- cover:start -->
## The issues in this repository

Each issue has its own folder with its own README and `reproduce.sh`. Pick one, open its folder, and follow "Reproduce it". The pictures are drawn from the recordings in that folder.

### [OpenIsle: Any website could make credentialed calls to the API](controls/openisle-cors-open-to-any-origin/)

OpenIsle is an open-source community forum. The change merged in PR 73 configured CORS (the browser rule that decides which other websites may call an API) to accept every origin while still allowing credentials. Any website a signed-in user visited could then make authenticated calls to the forum's API on their behalf. **Security, access control, web requests.** Control case: HEAD introduced the defect (CWE-942).

[![What goes wrong](controls/openisle-cors-open-to-any-origin/diagrams/issue-flow.svg)](controls/openisle-cors-open-to-any-origin/)

<details><summary>Show the before and after traces</summary>

**Before** (BASE `6a83a5c35`): no CORS filter answers the foreign preflight, so the browser refuses the cross-site call.

![sequence-base](controls/openisle-cors-open-to-any-origin/diagrams/sequence-base.png)

**After** (HEAD `d540c995a`): the new `CorsFilter` checks the origin against a configuration that allows any origin with credentials, and grants the foreign preflight. The test fails.

![sequence-head](controls/openisle-cors-open-to-any-origin/diagrams/sequence-head.png)

</details>

Reproduce: [controls/openisle-cors-open-to-any-origin/](controls/openisle-cors-open-to-any-origin/) (see its README).
<!-- cover:end -->

AppMap gold trace review cases for openisle: each case folder holds the setup files Devin wrote (appmap.yml, the gold trace manifest, focused tests, setup scripts), the recordings, the review, and a `reproduce.sh` that rebuilds it.

How every case is built is in [PROTOCOL.md](PROTOCOL.md). Folder layout is the same as the original `evlawler/goldtrace-examples` repository, so relative paths in the scripts still work.

## Cases

- [`controls/openisle-cors-open-to-any-origin`](controls/openisle-cors-open-to-any-origin) — from `main`

Copied from `evlawler/goldtrace-examples` on 2026-11-23. That repository is unchanged and still holds the full history and Devin's original branches.
