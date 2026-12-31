# Host the website

The website is a static build in `apps/site/dist`. Each step below is public, so the owner does it or approves it.

Use Cloudflare **Pages**, not Workers. A Workers custom domain needs a zone on your Cloudflare account. You do not own the `is-a.dev` zone. Pages accepts a CNAME from another DNS provider.

## 1. Publish to Cloudflare Pages

`<project>` becomes `<project>.pages.dev`. Choose a free name.

```sh
pnpm --filter @spellbook/site build
npx wrangler login
npx wrangler pages project create <project> --production-branch main
npx wrangler pages deploy apps/site/dist --project-name <project>
```

## 2. Attach the name in Pages first

In the Cloudflare dashboard, open the project, then **Custom domains**, and add `spellbook.is-a.dev`. If the CNAME exists before this step, the address shows error 522.

## 3. Ask is-a.dev for the name

Open a pull request on [is-a-dev/register](https://github.com/is-a-dev/register) with the file `domains/spellbook.json`. Read their current rules first.

```json
{
  "owner": { "username": "adhamhaithameid" },
  "records": { "CNAME": "<project>.pages.dev" }
}
```

On 2026-12-30, `domains/spellbook.json` did not exist, so the name was free.

## 4. After the name works

- Add cards for the website and the library to `repodeck.config.json`.
- Make `og:image` in `apps/site/src/lib/Head.svelte` a full address.

Sources: [Pages custom domains](https://developers.cloudflare.com/pages/configuration/custom-domains/), [is-a.dev guide for Pages](https://docs.is-a.dev/guides/cloudflare-pages/).
