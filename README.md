# Brinovax Public Website

The Brinovax Website Hosting marketing site — React + Vite + TypeScript. This repository
holds the site's source and the workflows that build and deploy it.

## Pages
`/` · `/how-it-works` · `/pricing` · `/about` · `/contact` (+ SPA 404 fallback).

## Local development
```bash
npm ci          # or: npm install
npm run dev      # http://localhost:5173
npm run lint
npm run typecheck
npm test
npm run build    # outputs ./dist (what gets deployed)
npm run preview  # serve the production build locally
```

## Contact form
The form validates on the client and, by default, **posts nothing** — it confirms
success client-side. To wire a real endpoint, set `VITE_CONTACT_ENDPOINT` (see
`.env.example`). No secrets are ever embedded in the client bundle.

## Deployment
The workflows in `.github/workflows/` deploy this site. The hosting itself (bucket,
CloudFront distribution, certificate, DNS and the deploy roles) is defined in the
[brinovax-infra-hosting](https://github.com/Bpbrinson/brinovax-infra-hosting) repository.

- **Push to `main`**: `scripts/build.sh` runs `npm ci`, lint, the type check, the unit
  tests and the Vite build. The result is deployed to dev and smoke tested.
- **Run workflow** (the `Deploy Brinovax website` workflow, started by hand from `main`):
  the same steps, then the build that passed on dev is promoted to prod. Prod is never
  rebuilt.
- **Rollback**: run the `Roll back the site` workflow with an environment and the commit
  to restore.

The workflows sign in to AWS through GitHub OIDC. No AWS keys are stored in this
repository. Each GitHub environment (`dev`, `prod`) holds four variables: `AWS_ROLE_ARN`,
`S3_BUCKET`, `CLOUDFRONT_DISTRIBUTION_ID` and `WEBSITE_URL`.

The distribution answers every path that is not a file with `/index.html` and a 200
status, so client-side routes work when opened directly.
