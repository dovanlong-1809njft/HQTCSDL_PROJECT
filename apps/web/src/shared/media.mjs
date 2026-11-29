export function safeMedia(value) {
  if (typeof value !== "string" || !value || /[\s\\\u0000-\u001f]/.test(value)) return null;
  if (value.startsWith("/media/") && !value.startsWith("//")) return value;
  try {
    const u = new URL(value);
    return u.protocol === "https:" && !u.username && !u.password ? value : null;
  } catch {
    return null;
  }
}

export function isImageUrl(value) {
  const safe = safeMedia(value);
  if (!safe) return false;
  if (/\.(png|jpe?g|gif|webp|avif)(?:[?#]|$)/i.test(safe)) return true;
  if (/^https:\/\/(picsum\.photos|fastly\.picsum\.photos|images\.unsplash\.com)\//i.test(safe)) {
    return true;
  }
  return false;
}

export function isVideoUrl(value) {
  return !!safeMedia(value) && /\.(mp4|webm)(?:[?#]|$)/i.test(value);
}

export function isPdfUrl(value) {
  return !!safeMedia(value) && /\.pdf(?:[?#]|$)/i.test(value);
}

const HONOR_MEDIA_RE = /\n?\[Minh chứng:\s*(\S+)\]\s*$/i;

export function splitHonorMedia(description) {
  if (typeof description !== "string" || !description) {
    return { text: description || "", media_url: "" };
  }
  const match = description.match(HONOR_MEDIA_RE);
  if (!match) {
    return { text: description, media_url: "" };
  }
  const media = safeMedia(match[1]) || "";
  const text = description.slice(0, match.index).trim();
  return { text, media_url: media };
}

export function joinHonorMedia(description, mediaUrl) {
  const cleanText = (description || "").replace(HONOR_MEDIA_RE, "").trim();
  const safe = safeMedia((mediaUrl || "").trim());
  if (!safe) return cleanText;
  return `${cleanText}\n[Minh chứng: ${safe}]`;
}
