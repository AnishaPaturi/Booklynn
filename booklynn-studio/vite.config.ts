import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  plugins: [react()],
  server: {
    port: 51491,
    host: "127.0.0.1",
    proxy: {
      "/api": {
        target: "http://127.0.0.1:51490",
        changeOrigin: true,
      },
    },
  },
  build: {
    outDir: "dist",
    sourcemap: false,
    rollupOptions: {
      output: {
        manualChunks: {
          three: ["three"],
          vendor: ["react", "react-dom", "jszip", "lucide-react"],
        },
      },
    },
  },
});
