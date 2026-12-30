import { readFileSync, existsSync } from "node:fs";
import { defineConfig } from "astro/config";
import starlight from "@astrojs/starlight";

function slugify(value) {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

function getApiSidebarItems() {
  const items = [{ label: "Overview", link: "/api/" }];
  const apiPath = new URL("./src/data/api.json", import.meta.url);

  if (existsSync(apiPath)) {
    const api = JSON.parse(readFileSync(apiPath, "utf8"));
    const categories = new Set();
    for (const exp of Object.values(api.values ?? {})) {
      categories.add(exp.category || "Other");
    }

    const order = Array.isArray(api.categoryOrder) ? api.categoryOrder : [];
    const ordered = [...categories].sort((a, b) => {
      const idxA = order.indexOf(a);
      const idxB = order.indexOf(b);
      if (idxA !== -1 && idxB !== -1) return idxA - idxB;
      if (idxA !== -1) return -1;
      if (idxB !== -1) return 1;
      return a.localeCompare(b);
    });

    for (const name of ordered) {
      items.push({ label: name, link: `/api/${slugify(name)}/` });
    }
  }

  items.push({ label: "Types", link: "/api/types/" });
  return items;
}

export default defineConfig({
  site: "https://flipbook-labs.github.io",
  base: "/storyteller",
  redirects: {
    "/api/Storyteller": "/storyteller/api/",
  },
  integrations: [
    starlight({
      title: "Storyteller",
      description: "Discovery and rendering of UI stories in Roblox.",
      favicon: "/favicon.svg",
      logo: {
        light: "./src/assets/logo-light.svg",
        dark: "./src/assets/logo-dark.svg",
        alt: "Storyteller",
      },
      social: [
        {
          icon: "github",
          label: "GitHub",
          href: "https://github.com/flipbook-labs/storyteller",
        },
        {
          icon: "discord",
          label: "Discord",
          href: "https://discord.com/channels/385151591524597761/1063913358740443336",
        },
      ],
      editLink: {
        baseUrl: "https://github.com/flipbook-labs/storyteller/edit/main/docs/",
      },
      customCss: ["./src/styles/custom.css"],
      expressiveCode: {
        themes: ["one-dark-pro", "one-light"],
      },
      components: {
        SocialIcons: "./src/components/SocialIcons.astro",
      },
      sidebar: [
        { label: "Introduction", link: "/" },
        {
          label: "Reference",
          items: [{ label: "Story Format", slug: "reference/story-format" }],
        },
        {
          label: "API Reference",
          items: getApiSidebarItems(),
        },
        {
          label: "Contributing",
          items: [
            { label: "Getting Started", slug: "contributing" },
            { label: "API Direction and Deprecations", slug: "contributing/deprecations" },
            { label: "Story Renderers", slug: "contributing/story-renderers" },
            { label: "Creating Releases", slug: "contributing/creating-releases" },
          ],
        },
      ],
    }),
  ],
});
