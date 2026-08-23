import type { MetadataRoute } from "next";
import { SITE_LAST_MODIFIED, absoluteUrl, indexableRoutes } from "@/lib/site";

export default function sitemap(): MetadataRoute.Sitemap {
  return indexableRoutes.map((route) => ({
    url: absoluteUrl(route.path),
    lastModified: SITE_LAST_MODIFIED,
    changeFrequency: route.path === "/" ? "weekly" : "monthly",
    priority: route.path === "/" ? 1 : 0.7,
  }));
}
