# Host the website

The website is a static build in `apps/site/dist`. It is on Cloudflare **Pages**, in the project `spellbook`: <https://spellbook-e3x.pages.dev>.

Do not use Workers. A Workers custom domain needs a zone on your Cloudflare account, and you do not own the `is-a.dev` zone. Pages accepts a CNAME from another DNS provider.

## Publish a new version

Nothing publishes the site by itself. Run these commands from the repository root:

```sh
pnpm --filter @spellbook/site build
npx wrangler@4 pages deploy apps/site/dist --project-name spellbook --branch main
```

If Wrangler says that you are not logged in, look for an empty `~/.wrangler` folder. Wrangler reads it before `~/Library/Preferences/.wrangler`.

Wrangler 4.177 and later creates a Workers project from `pages project create`. To make a Pages project, use the dashboard or the API.

## The domain

The name is `spellbook.adhamhaithameid.is-a.dev`. It is a subdomain of `adhamhaithameid.is-a.dev`, which you own.

- The name is attached to the Pages project (**Custom domains**). This step must come first, or the address shows error 522.
- The request is [is-a-dev/register#68854](https://github.com/is-a-dev/register/pull/68854), with the file `domains/spellbook.adhamhaithameid.json`.

## After the name works

- Change the website and library links in `repodeck.config.json` to the new name.
- Make `og:image` in `apps/site/src/lib/Head.svelte` a full address.

Sources: [Pages custom domains](https://developers.cloudflare.com/pages/configuration/custom-domains/), [is-a.dev guide for Pages](https://docs.is-a.dev/guides/cloudflare-pages/).
