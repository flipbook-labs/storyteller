import { defineConfig } from "astro/config";
import starlight from "@astrojs/starlight";
import { starlightLuauApi } from "./plugins/starlight-luau-api/index.ts";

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
      plugins: [
        starlightLuauApi({
          apiPath: "./src/data/api.json",
          repoUrl: "https://github.com/flipbook-labs/storyteller",
        }),
      ],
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
          items: [],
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
