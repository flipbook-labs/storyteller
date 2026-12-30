import { marked } from "marked";
import { api as rawApi, config } from "virtual:starlight-luau-api";

export const REPO_URL = config.repoUrl;
export const BASE_PATH = import.meta.env.BASE_URL.replace(/\/$/, "");
export const API_BASE_PATH = `${BASE_PATH}/${config.baseRoute}`;
export const PACKAGE_TITLE = config.packageTitle;

export interface SourceLocation {
  file: string;
  line: number;
}

export interface DocTag {
  name: string;
  value: string;
}

export interface DocComment {
  description: string;
  summary?: string;
  tags: DocTag[];
  deprecated?: string;
  since?: string;
}

export interface GenericParam {
  name: string;
  displayName?: string;
  isPack: boolean;
  default?: TypeExpr;
}

export interface FunctionParam {
  name?: string;
  type: TypeExpr;
}

export interface TableProperty {
  name: string;
  access?: string;
  type: TypeExpr;
}

export interface TableIndexer {
  access?: string;
  key: TypeExpr;
  value: TypeExpr;
}

export interface TypePackExpr {
  tag: "Explicit" | "Variadic" | "Generic";
  types?: TypeExpr[];
  tail?: TypePackExpr;
  type?: TypeExpr;
  name?: string;
  displayName?: string;
}

export interface TypeExpr {
  tag:
    | "Reference"
    | "Singleton"
    | "Optional"
    | "Union"
    | "Intersection"
    | "Array"
    | "Table"
    | "Function"
    | "Typeof";
  prefix?: string;
  name?: string;
  displayName?: string;
  parameters?: TypeExpr[];
  value?: string | boolean;
  inner?: TypeExpr;
  access?: string;
  members?: TypeExpr[];
  properties?: Record<string, TableProperty>;
  indexer?: TableIndexer;
  generics?: GenericParam[];
  params?: FunctionParam[];
  vararg?: TypePackExpr;
  returns?: TypePackExpr;
  raw?: string;
}

export interface ValueExport {
  name: string;
  type: TypeExpr;
  signature: string;
  declaration?: string;
  doc?: DocComment;
  location?: SourceLocation;
  category?: string;
}

export interface TypeExport {
  name: string;
  generics: GenericParam[];
  type: TypeExpr;
  signature: string;
  declaration?: string;
  doc?: DocComment;
  location?: SourceLocation;
}

export interface ApiSurface {
  schemaVersion: number;
  entryModule: string;
  ref?: string;
  doc?: DocComment;
  categoryOrder?: string[];
  values: Record<string, ValueExport>;
  types: Record<string, TypeExport>;
  warnings: Array<{ exportKind?: string; exportName?: string; message: string }>;
}

export interface CategoryGroup {
  name: string;
  slug: string;
  exports: ValueExport[];
}

export type AsideVariant = "note" | "tip" | "caution" | "danger";

export type DocSegment =
  | { kind: "markdown"; html: string }
  | { kind: "code"; code: string; lang: string; title?: string }
  | { kind: "aside"; variant: AsideVariant; title?: string; html: string };

export const api: ApiSurface = rawApi;

export function slugify(value: string): string {
  return value
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

export function getCategories(): CategoryGroup[] {
  const byName = new Map<string, ValueExport[]>();

  for (const exp of Object.values(api.values)) {
    const category = exp.category || "Other";
    const list = byName.get(category) ?? [];
    list.push(exp);
    byName.set(category, list);
  }

  const order = Array.isArray(api.categoryOrder) ? api.categoryOrder : [];
  const orderedNames = [...byName.keys()].sort((a, b) => {
    const idxA = order.indexOf(a);
    const idxB = order.indexOf(b);
    if (idxA !== -1 && idxB !== -1) return idxA - idxB;
    if (idxA !== -1) return -1;
    if (idxB !== -1) return 1;
    return a.localeCompare(b);
  });

  return orderedNames.map((name) => ({
    name,
    slug: slugify(name),
    exports: (byName.get(name) ?? []).sort((a, b) => a.name.localeCompare(b.name)),
  }));
}

export function getSortedTypes(): TypeExport[] {
  return Object.values(api.types).sort((a, b) => a.name.localeCompare(b.name));
}

const symbolUrlMap = new Map<string, string>();
for (const group of getCategories()) {
  for (const exp of group.exports) {
    symbolUrlMap.set(exp.name, `${API_BASE_PATH}/${group.slug}/#${slugify(exp.name)}`);
  }
}
for (const typeExp of getSortedTypes()) {
  symbolUrlMap.set(typeExp.name, `${API_BASE_PATH}/types/#${slugify(typeExp.name)}`);
}

export function resolveSymbolUrl(name: string): string | undefined {
  return symbolUrlMap.get(name);
}

export function getExportKind(exp: ValueExport): "function" | "value" {
  return exp.type.tag === "Function" ? "function" : "value";
}

export function getSourceUrl(location?: SourceLocation): string | undefined {
  if (!location || !REPO_URL) return undefined;
  const ref = api.ref && api.ref !== "working tree" ? api.ref : "main";
  return `${REPO_URL}/blob/${ref}/${location.file}#L${location.line}`;
}

export function formatGenericNames(generics?: GenericParam[]): string {
  if (!generics || generics.length === 0) return "";
  return `<${generics.map((g) => `${g.displayName ?? g.name}${g.isPack ? "..." : ""}`).join(", ")}>`;
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function renderGenericParamHtml(param: GenericParam): string {
  const name = escapeHtml(param.displayName ?? param.name);
  const pack = param.isPack ? "..." : "";
  if (param.default) {
    return `${name}${pack} = ${renderTypeHtml(param.default)}`;
  }
  return `${name}${pack}`;
}

export function renderTypeHtml(expr: TypeExpr): string {
  switch (expr.tag) {
    case "Singleton":
      return escapeHtml(
        typeof expr.value === "string" ? JSON.stringify(expr.value) : String(expr.value)
      );
    case "Reference": {
      const display = expr.displayName ?? expr.name ?? "";
      const fullName = expr.prefix ? `${expr.prefix}.${display}` : display;
      const href = expr.prefix ? undefined : resolveSymbolUrl(display);
      const linked = href
        ? `<a class="api-type-link" href="${escapeHtml(href)}">${escapeHtml(fullName)}</a>`
        : escapeHtml(fullName);
      if (expr.parameters && expr.parameters.length > 0) {
        const params = expr.parameters.map(renderTypeHtml).join(", ");
        return `${linked}&lt;${params}&gt;`;
      }
      return linked;
    }
    case "Optional": {
      if (!expr.inner) return "nil";
      const inner = renderTypeHtml(expr.inner);
      const needsParens =
        expr.inner.tag === "Union" ||
        expr.inner.tag === "Intersection" ||
        expr.inner.tag === "Function";
      return needsParens ? `(${inner})?` : `${inner}?`;
    }
    case "Union":
      return (expr.members ?? [])
        .map((member) => {
          const rendered = renderTypeHtml(member);
          return member.tag === "Function" ? `(${rendered})` : rendered;
        })
        .join(" | ");
    case "Intersection":
      return (expr.members ?? [])
        .map((member) => {
          const rendered = renderTypeHtml(member);
          return member.tag === "Function" || member.tag === "Union"
            ? `(${rendered})`
            : rendered;
        })
        .join(" &amp; ");
    case "Array":
      return `{ ${expr.inner ? renderTypeHtml(expr.inner) : "unknown"} }`;
    case "Table": {
      const parts: string[] = [];
      if (expr.indexer) {
        const access = expr.indexer.access ? `${escapeHtml(expr.indexer.access)} ` : "";
        parts.push(
          `${access}[${renderTypeHtml(expr.indexer.key)}]: ${renderTypeHtml(expr.indexer.value)}`
        );
      }
      if (expr.properties) {
        for (const prop of Object.values(expr.properties).sort((a, b) =>
          a.name.localeCompare(b.name)
        )) {
          const access = prop.access ? `${escapeHtml(prop.access)} ` : "";
          parts.push(`${access}${escapeHtml(prop.name)}: ${renderTypeHtml(prop.type)}`);
        }
      }
      if (parts.length === 0) return "{}";
      return `{ ${parts.join(", ")} }`;
    }
    case "Function": {
      const generics = expr.generics?.length
        ? `&lt;${expr.generics.map(renderGenericParamHtml).join(", ")}&gt;`
        : "";
      const params = (expr.params ?? []).map((param) =>
        param.name
          ? `${escapeHtml(param.name)}: ${renderTypeHtml(param.type)}`
          : renderTypeHtml(param.type)
      );
      if (expr.vararg) {
        params.push(renderTypePackHtml(expr.vararg));
      }
      const returns = renderTypePackHtml(expr.returns);
      return `${generics}(${params.join(", ")}) -&gt; ${returns}`;
    }
    case "Typeof":
      return `typeof(${escapeHtml(expr.raw ?? "")})`;
    default:
      return escapeHtml(expr.raw ?? "unknown");
  }
}

export function renderTypePackHtml(pack?: TypePackExpr): string {
  if (!pack) return "()";
  if (pack.tag === "Variadic") {
    return `...${pack.type ? renderTypeHtml(pack.type) : "unknown"}`;
  }
  if (pack.tag === "Generic") {
    return `${escapeHtml(pack.displayName ?? pack.name ?? "T")}...`;
  }
  const rawTypes = Array.isArray(pack.types) ? pack.types : [];
  const items = rawTypes.map(renderTypeHtml);
  if (pack.tail) {
    items.push(renderTypePackHtml(pack.tail));
  }
  if (items.length === 0) return "()";
  if (items.length === 1 && !pack.tail) return items[0];
  return `(${items.join(", ")})`;
}

export function formatSummaryHtml(summary: string): string {
  const cleaned = summary
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/(?<!\!)\[([A-Za-z_][A-Za-z0-9_.]*)\](?!\(|\[)/g, "`$1`");
  return marked.parseInline(cleaned, { async: false });
}

function rewriteDocLinks(markdown: string): string {
  return markdown.replace(/(?<!\!)\[([A-Za-z_][A-Za-z0-9_.]*)\](?!\(|\[)/g, (match, symbol: string) => {
    const url = resolveSymbolUrl(symbol);
    if (!url) return match;
    return `[\`${symbol}\`](${url})`;
  });
}

const ASIDE_KIND_MAP: Record<string, AsideVariant> = {
  note: "note",
  info: "note",
  tip: "tip",
  caution: "caution",
  warning: "caution",
  danger: "danger",
};

function splitProseAndAsides(markdown: string): DocSegment[] {
  const segments: DocSegment[] = [];
  const asideRegex =
    /^:::(note|info|tip|caution|warning|danger)(?:\[([^\]]+)\]|[ \t]+([^\n]+))?[ \t]*\n([\s\S]*?)\n:::[ \t]*$/gm;
  let lastIndex = 0;

  for (const match of markdown.matchAll(asideRegex)) {
    const start = match.index ?? 0;
    const before = markdown.slice(lastIndex, start).trim();
    if (before) {
      const html = marked.parse(rewriteDocLinks(before), { async: false });
      segments.push({ kind: "markdown", html });
    }

    const rawKind = match[1].toLowerCase();
    const variant = ASIDE_KIND_MAP[rawKind] ?? "note";
    const title = (match[2] ?? match[3])?.trim() || undefined;
    const body = match[4].trim();
    const html = marked.parse(rewriteDocLinks(body), { async: false });
    segments.push({ kind: "aside", variant, title, html });

    lastIndex = start + match[0].length;
  }

  const tail = markdown.slice(lastIndex).trim();
  if (tail) {
    const html = marked.parse(rewriteDocLinks(tail), { async: false });
    segments.push({ kind: "markdown", html });
  }

  return segments;
}

export function splitDocComment(markdown: string): DocSegment[] {
  const segments: DocSegment[] = [];
  const fenceRegex = /```([a-zA-Z0-9_-]*)(?:[ \t]+title="([^"]+)")?[ \t]*\n([\s\S]*?)```/g;
  let lastIndex = 0;

  for (const match of markdown.matchAll(fenceRegex)) {
    const start = match.index ?? 0;
    const prose = markdown.slice(lastIndex, start).trim();
    if (prose) {
      segments.push(...splitProseAndAsides(prose));
    }

    const rawLang = match[1] || "text";
    const lang = rawLang === "lua" ? "luau" : rawLang;
    const title = match[2];
    const code = match[3].replace(/\n$/, "");
    segments.push({ kind: "code", code, lang, title });

    lastIndex = start + match[0].length;
  }

  const tail = markdown.slice(lastIndex).trim();
  if (tail) {
    segments.push(...splitProseAndAsides(tail));
  }

  return segments;
}

export function getDisplayTags(doc?: DocComment): string[] {
  if (!doc) return [];
  return doc.tags.filter((t) => t.name === "tag" && t.value !== "").map((t) => t.value);
}
