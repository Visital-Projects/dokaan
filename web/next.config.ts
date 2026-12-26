import type { NextConfig } from "next";
import { readFileSync } from "fs";
import { dirname, join } from "path";
import { fileURLToPath } from "url";
import withPWAInit from "@ducanh2912/next-pwa";

const workspaceRoot = dirname(fileURLToPath(import.meta.url));

const withPWA = withPWAInit({
  dest: "public",
  disable: process.env.NODE_ENV === "development",
  register: true,
  cacheOnFrontEndNav: true,
  aggressiveFrontEndNavCaching: true,
  reloadOnOnline: true,
});

// Read package.json to get version
const packageJson = JSON.parse(
  readFileSync(join(workspaceRoot, "package.json"), "utf8"),
);
const { version = "0" } = packageJson;
const isExport =
  process.env.NODE_ENV === "production" &&
  process.env.NEXT_PUBLIC_SSR !== "true";

const constructApiBaseUrl = (baseUrl: string | undefined): string => {
  if (!baseUrl) {
    return "";
  }

  const trimmedUrl = baseUrl.trim();
  if (!trimmedUrl) {
    return "";
  }

  try {
    const url = new URL(trimmedUrl);
    const pathname = url.pathname.replace(/\/$/, "");
    url.pathname = `${pathname}/api`;
    return url.toString().replace(/\/$/, "");
  } catch {
    return trimmedUrl.endsWith("/api")
      ? trimmedUrl.replace(/\/$/, "")
      : `${trimmedUrl.replace(/\/$/, "")}/api`;
  }
};

const apiBaseUrl =
  process.env.INTERNAL_API_URL?.trim().replace(/\/$/, "") ||
  process.env.NEXT_PUBLIC_API_URL?.trim().replace(/\/$/, "") ||
  constructApiBaseUrl(process.env.NEXT_PUBLIC_ADMIN_PANEL_URL);

const routeConfig: Pick<NextConfig, "headers" | "rewrites"> = isExport
  ? {}
  : {
      async rewrites() {
        if (process.env.NODE_ENV !== "development" || !apiBaseUrl) {
          return [];
        }

        return {
          beforeFiles: [
            {
              source: "/__dev_api/:path*",
              destination: `${apiBaseUrl}/:path*`,
            },
            {
              source: "/__dev_api/:path*/",
              destination: `${apiBaseUrl}/:path*/`,
            },
          ],
          afterFiles: [],
          fallback: [],
        };
      },
      async headers() {
        // Security headers for all routes
        const securityHeaders = [
          {
            key: "X-DNS-Prefetch-Control",
            value: "on",
          },
          {
            key: "Strict-Transport-Security",
            value: "max-age=63072000; includeSubDomains; preload",
          },
          {
            key: "X-Frame-Options",
            value: "SAMEORIGIN",
          },
          {
            key: "X-Content-Type-Options",
            value: "nosniff",
          },
          {
            key: "X-XSS-Protection",
            value: "1; mode=block",
          },
          {
            key: "Referrer-Policy",
            value: "strict-origin-when-cross-origin",
          },
          {
            key: "Permissions-Policy",
            value:
              "camera=(), microphone=(), geolocation=(self), interest-cohort=()",
          },
          {
            key: "Cross-Origin-Resource-Policy",
            value: "cross-origin",
          },
          {
            key: "Cross-Origin-Opener-Policy",
            value: "same-origin-allow-popups",
          },
        ];

        return [
          // Apply security headers to all routes
          {
            source: "/:path*",
            headers: securityHeaders,
          },
          {
            source: "/sitemap.xml",
            headers: [
              {
                key: "Content-Type",
                value: "application/xml; charset=utf-8",
              },
              {
                key: "Cache-Control",
                value: "public, max-age=3600, s-maxage=3600",
              },
            ],
          },
          {
            source: "/sitemap.xsl",
            headers: [
              {
                key: "Content-Type",
                value: "application/xslt+xml; charset=utf-8",
              },
              {
                key: "Cache-Control",
                value: "public, max-age=86400, s-maxage=86400",
              },
            ],
          },
          {
            source: "/robots.txt",
            headers: [
              {
                key: "Content-Type",
                value: "text/plain; charset=utf-8",
              },
              {
                key: "Cache-Control",
                value: "public, max-age=3600, s-maxage=3600",
              },
            ],
          },
        ];
      },
    };

const remotePatterns: any[] = [
  {
    protocol: "https",
    hostname: "**",
  },
];

const addRemotePattern = (urlStr: string | undefined) => {
  if (!urlStr) return;
  try {
    const parsed = new URL(urlStr.trim());
    const protocol = parsed.protocol.replace(":", "");
    const hostname = parsed.hostname;
    const port = parsed.port || undefined;

    const exists = remotePatterns.some(
      (pattern) =>
        pattern.hostname === hostname &&
        pattern.protocol === protocol &&
        pattern.port === port
    );

    if (!exists) {
      remotePatterns.push({
        protocol,
        hostname,
        port,
        pathname: "/**",
      });
    }
  } catch (e) {
    // Ignore invalid URLs
  }
};

addRemotePattern(process.env.NEXT_PUBLIC_ADMIN_PANEL_URL);
addRemotePattern(process.env.NEXT_PUBLIC_API_URL);

const nextConfig: NextConfig = {
  transpilePackages: ["@heroui/system", "@heroui/react"],
  turbopack: {
    root: workspaceRoot,
  },
  reactStrictMode: true,
  output: isExport ? "export" : undefined,
  trailingSlash: true,
  images: {
    unoptimized: isExport,
    formats: ["image/avif", "image/webp"],
    deviceSizes: [640, 750, 828, 1080, 1200, 1920, 2048, 3840],
    imageSizes: [16, 32, 48, 64, 96, 128, 256, 384],
    minimumCacheTTL: 60,
    dangerouslyAllowSVG: true,
    contentDispositionType: "attachment",
    remotePatterns,
  },
  experimental: {
    scrollRestoration: true,
    optimizePackageImports: ["@heroui/react", "lucide-react", "react-icons"],
  },
  allowedDevOrigins: ["localhost", "127.0.0.1", "*.localhost"],
  env: {
    NEXT_PUBLIC_APP_VERSION: version,
  },
  compress: true,
  poweredByHeader: false,
  compiler: {
    removeConsole:
      process.env.NODE_ENV === "production"
        ? {
            exclude: ["error", "warn"],
          }
        : false,
  },
  ...routeConfig,
};

export default withPWA(nextConfig);
