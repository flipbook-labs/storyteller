import { readFileSync } from "node:fs";

function readPackageVersion(): string {
  const wallyPath = new URL("../../../wally.toml", import.meta.url);
  const content = readFileSync(wallyPath, "utf8");
  const match = content.match(/^version\s*=\s*"([^"]+)"/m);
  if (!match) {
    throw new Error(`Could not find package version in ${wallyPath.pathname}`);
  }
  return match[1];
}

export const packageVersion = readPackageVersion();
