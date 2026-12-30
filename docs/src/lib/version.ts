import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

function findChangewritePath(): string {
  const candidates = [
    resolve(process.cwd(), "changewrite.luau"),
    resolve(process.cwd(), "../changewrite.luau"),
  ];
  for (const candidate of candidates) {
    if (existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(`Could not find changewrite.luau from ${process.cwd()}`);
}

function readPackageVersion(): string {
  const configPath = findChangewritePath();
  const content = readFileSync(configPath, "utf8");
  const match = content.match(/\bcurrent\s*=\s*"([^"]+)"/);
  if (!match) {
    throw new Error(`Could not find package version in ${configPath}`);
  }
  return match[1];
}

export const packageVersion = readPackageVersion();
