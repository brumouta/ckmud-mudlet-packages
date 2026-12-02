# Plugin catalog for the CKMud desktop client

> **Replaced by the static catalog.** The client now takes community catalogs (Plugins → Browse
> plugin catalog → Manage catalogs), so every release publishes
> `https://brumouta.github.io/ckmud-mudlet-packages/catalog.json` to GitHub Pages
> (tools/plugin_catalog.py). This proxy can be retired once nobody points the desktop app's test
> catalog address at it.

The CKMud client only installs and updates plugins through its catalog
(`https://ckmud.com/plugins/api.php`). This small Vercel function speaks the same API and serves:

- **the official catalog**, passed through: its plugins, their downloads and **Unlock private**
  (the client's token goes on to ckmud.com, never cookies);
- **our plugins**, added to the list from the latest GitHub release of this repository: today
  `gumshoe.xml`. Name, version and description come from its `mud.plugin.register{...}`; size and
  sha256 from the file itself. A new release shows up within 5 minutes, and the client offers it
  as **New Update!**. Nothing needs redeploying for a release.

Live at **https://ckmud-plugin-catalog.vercel.app/api.php** (Vercel project `ckmud-plugin-catalog`).

## Using it in the desktop app

1. Copy `https://ckmud-plugin-catalog.vercel.app/api.php`.
2. **Help → Plugin catalog → Use test catalog address from clipboard…**
3. Open the client's Plugin catalog as usual: Gumshoe is listed next to the official plugins.
   **Help → Plugin catalog → Use official catalog** switches back.

Only the desktop app has that menu; the web and phone clients always use the official catalog.

## Adding a plugin

Add its id to `OURS` in `api/catalog.js` (the release must have `<id>.xml`), run
`node catalog/test.mjs`, then `vercel deploy --prod` from this folder.
