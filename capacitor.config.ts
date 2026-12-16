import type { CapacitorConfig } from '@capacitor/cli';

// Pack the Plane — Capacitor config.
// Bundle ID com.andmore.packtheplane (AndMore Games). Once the app is
// created in App Store Connect this can never change.
const config: CapacitorConfig = {
  appId: 'com.andmore.packtheplane',
  appName: 'Pack the Plane',
  webDir: 'www',
  server: {
    androidScheme: 'https',
    // No `url` on purpose: the game is bundled locally in www/ and must
    // work fully offline (App Store Guideline 4.2).
  },
  ios: {
    contentInset: 'always',
  },
  plugins: {
    StatusBar: {
      style: 'DARK',
      backgroundColor: '#0b2a52',
    },
  },
};

export default config;
