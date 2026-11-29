import type { Config } from 'tailwindcss';

export default {
  content: ['./app/**/*.{ts,tsx}', './components/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        accent: { DEFAULT: '#0f766e', soft: '#ccfbf1', ink: '#134e4a' },
      },
      fontFamily: { sans: ['"IBM Plex Sans Arabic"', 'Tahoma', 'system-ui', 'sans-serif'] },
      keyframes: {
        glow: { '0%': { boxShadow: '0 0 0 0 rgba(15,118,110,.45)' }, '100%': { boxShadow: '0 0 0 14px rgba(15,118,110,0)' } },
        slidein: { '0%': { opacity: '0', transform: 'translateY(-8px)' }, '100%': { opacity: '1', transform: 'translateY(0)' } },
      },
      animation: { glow: 'glow 1.6s ease-out 2', slidein: 'slidein .45s ease-out' },
    },
  },
  plugins: [],
} satisfies Config;
