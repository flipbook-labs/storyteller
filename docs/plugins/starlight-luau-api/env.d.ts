declare module "virtual:starlight-luau-api" {
  import type { ApiSurface } from "./lib/api";

  export interface StarlightLuauApiConfig {
    repoUrl: string;
    baseRoute: string;
    packageTitle: string;
  }

  export const api: ApiSurface;
  export const config: StarlightLuauApiConfig;
}
