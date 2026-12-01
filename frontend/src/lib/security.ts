const LOCAL_ORIGIN = "https://sukinime.invalid";

export function isSafeLocalPath(value: string | null | undefined): boolean {
  if (!value || !value.startsWith("/") || value.startsWith("//")) return false;
  if (value.includes("\\") || /%2f|%5c/i.test(value)) return false;

  try {
    return new URL(value, LOCAL_ORIGIN).origin === LOCAL_ORIGIN;
  } catch {
    return false;
  }
}

export function safeLocalPath(value: string | null | undefined): string {
  return isSafeLocalPath(value) ? (value as string) : "/";
}

export function isSafeEmbedUrl(value: string | null | undefined): boolean {
  if (!value) return false;

  try {
    const parsed = new URL(value);
    return parsed.protocol === "https:" || parsed.protocol === "http:";
  } catch {
    return false;
  }
}
