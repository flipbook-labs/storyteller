import { existsSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import type { StarlightPlugin } from "@astrojs/starlight/types";

export interface StarlightLuauApiOptions {
  /** Path to the extracted `api.json` file, relative to the Astro project root. */
  apiPath: string;
  /** Repository URL used to build source links (for example, `https://github.com/org/repo`). */
  repoUrl?: string;
  /** Base route segment for the generated API reference (defaults to `"api"`). */
  baseRoute?: string;
  /** Sidebar group label to populate with generated API links (defaults to `"API Reference"`). */
  sidebarLabel?: string;
}

interface SidebarApiJson {
  categoryOrder?: string[];
  values?: Record<string, { category?: string }>;
}

const VIRTUAL_MODULE_ID = "virtual:starlight-luau-api";
const RESOLVED_VIRTUAL_MODULE_ID = `\0${VIRTUAL_MODULE_ID}`;

function slugify(value: string): string {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

function normalizeRouteSegment(segment: string): string {
  return segment.replace(/^\/+|\/+$/g, "") || "api";
}

function resolveTitle(title: unknown): string {
  if (typeof title === "string") return title;
  if (title && typeof title === "object") {
    const first = Object.values(title as Record<string, unknown>).find(
      (value): value is string => typeof value === "string"
    );
    if (first) return first;
  }
  return "Package";
}

function buildApiSidebarItems(apiPath: string, baseRoute: string) {
  const items = [{ label: "Overview", link: `/${baseRoute}/` }];

  if (existsSync(apiPath)) {
    const api = JSON.parse(readFileSync(apiPath, "utf8")) as SidebarApiJson;
    const categories = new Set<string>();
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
      items.push({ label: name, link: `/${baseRoute}/${slugify(name)}/` });
    }
  }

  items.push({ label: "Types", link: `/${baseRoute}/types/` });
  return items;
}

export function starlightLuauApi(options: StarlightLuauApiOptions): StarlightPlugin {
  const baseRoute = normalizeRouteSegment(options.baseRoute ?? "api");
  const sidebarLabel = options.sidebarLabel ?? "API Reference";
  const repoUrl = options.repoUrl?.replace(/\/+$/, "") ?? "";

  return {
    name: "starlight-luau-api",
    hooks: {
      "config:setup"({ astroConfig, config, updateConfig, addIntegration }) {
        const resolvedApiPath = fileURLToPath(new URL(options.apiPath, astroConfig.root));
        const apiItems = buildApiSidebarItems(resolvedApiPath, baseRoute);
        const packageTitle = resolveTitle(config.title);

        const existingSidebar = config.sidebar ?? [];
        let replacedGroup = false;
        const nextSidebar = existingSidebar.map((entry) => {
          if (
            typeof entry === "object" &&
            entry !== null &&
            "label" in entry &&
            entry.label === sidebarLabel &&
            "items" in entry
          ) {
            replacedGroup = true;
            return { ...entry, items: apiItems };
          }
          return entry;
        });

        if (!replacedGroup) {
          nextSidebar.push({
            label: sidebarLabel,
            items: apiItems,
          });
        }

        const pluginCssPath = fileURLToPath(new URL("./styles/api.css", import.meta.url));
        const existingCss = config.customCss ?? [];

        updateConfig({
          sidebar: nextSidebar,
          customCss: [...existingCss, pluginCssPath],
        });

        const indexRoutePath = fileURLToPath(new URL("./routes/index.astro", import.meta.url));
        const slugRoutePath = fileURLToPath(new URL("./routes/[slug].astro", import.meta.url));

        addIntegration({
          name: "starlight-luau-api",
          hooks: {
            "astro:config:setup"({ injectRoute, updateConfig: updateAstroConfig }) {
              injectRoute({
                pattern: `/${baseRoute}`,
                entrypoint: indexRoutePath,
              });
              injectRoute({
                pattern: `/${baseRoute}/[slug]`,
                entrypoint: slugRoutePath,
              });

              updateAstroConfig({
                vite: {
                  plugins: [
                    {
                      name: "vite-plugin-starlight-luau-api",
                      resolveId(id) {
                        if (id === VIRTUAL_MODULE_ID) {
                          return RESOLVED_VIRTUAL_MODULE_ID;
                        }
                        return undefined;
                      },
                      load(id) {
                        if (id !== RESOLVED_VIRTUAL_MODULE_ID) {
                          return undefined;
                        }
                        const pluginConfig = {
                          repoUrl,
                          baseRoute,
                          packageTitle,
                        };
                        return [
                          `import rawApi from ${JSON.stringify(resolvedApiPath)};`,
                          `export const api = rawApi;`,
                          `export const config = ${JSON.stringify(pluginConfig)};`,
                        ].join("\n");
                      },
                    },
                  ],
                },
              });
            },
          },
        });
      },
    },
  };
}
