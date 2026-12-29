import { readFileSync } from "node:fs";

function readPackageVersion(): string {
  const configPath = new URL("../../../changewrite.luau", import.meta.url);
  const content = readFileSync(configPath, "utf8");
  const match = content.match(/\bcurrent\s*=\s*"([^"]+)"/);
  if (!match) {
    throw new Error(`Could not find package version in ${configPath.pathname}`);
  }
  return match[1];
}

export const packageVersion = readPackageVersion();
