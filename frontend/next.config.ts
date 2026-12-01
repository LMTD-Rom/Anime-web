import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  images: {
    remotePatterns: [
      {
        protocol: "https",
        hostname: "i0.wp.com",
      },
      {
        protocol: "https",
        hostname: "anoboy7.com",
      },
      {
        protocol: "https",
        hostname: "s13.nontonanimeid.boats",
      },
      {
        protocol: "https",
        hostname: "samehadaku.li",
      },
    ],
  },
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          { key: "X-Frame-Options", value: "DENY" },
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "Strict-Transport-Security", value: "max-age=31536000; includeSubDomains; preload" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          { key: "Permissions-Policy", value: "geolocation=(), microphone=(), camera=(), payment=()" },
          { key: "Content-Security-Policy", value: "frame-ancestors 'none'" },
          { key: "Content-Security-Policy-Report-Only", value: [
            "default-src 'self'",
            "script-src 'self' 'unsafe-inline' https://*.profitablecpmratenetwork.com https://*.profitableratecpm.com https://*.profitableformat.com https://www.highperformanceformat.com",
            "style-src 'self' 'unsafe-inline'",
            "img-src 'self' data: https:",
            "font-src 'self' data:",
            "connect-src 'self' https://*.supabase.co https://*.googleapis.com https://*.google.com https://accounts.google.com https://*.profitablecpmratenetwork.com https://*.profitableratecpm.com https://*.profitableformat.com",
            "frame-src 'self' https:",
            "media-src 'self' https:",
            "frame-ancestors 'none'",
          ].join("; ") },
        ],
      },
    ];
  },
};

export default nextConfig;
