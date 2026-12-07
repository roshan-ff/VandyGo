import type { Metadata, Viewport } from 'next';
import { Inter } from 'next/font/google';
import type { ReactNode } from 'react';
import './globals.css';

const inter = Inter({ subsets: ['latin'], display: 'swap', variable: '--font-inter' });

export const metadata: Metadata = {
  title: 'VandyGo Admin',
  description: 'Internal operations console.',
  robots: { index: false, follow: false },
};

export const viewport: Viewport = { themeColor: '#0E7C86', width: 'device-width', initialScale: 1 };

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en-IN" className={inter.variable}>
      <body className="min-h-dvh font-[family-name:var(--font-inter)] antialiased">{children}</body>
    </html>
  );
}
