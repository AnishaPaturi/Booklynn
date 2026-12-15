const {
  withAppBuildGradle,
  withMainApplication,
} = require("expo/config-plugins");

// Keep CMake's hashable object paths short even under OneDrive on Windows.
// Give each checkout a separate directory to avoid stale absolute references.
module.exports = function withAndroidPaths(config) {
  if (process.env.BOOKLYNN_BUNDLE_DEBUG === "1") {
    config = withMainApplication(config, (mod) => {
      mod.modResults.contents = mod.modResults.contents.replace(
        "getUseDeveloperSupport(): Boolean = BuildConfig.DEBUG",
        "getUseDeveloperSupport(): Boolean = false",
      );
      return mod;
    });
  }
  return withAppBuildGradle(config, (mod) => {
    const file = mod.modResults;
    if (file.language !== "groovy")
      throw Error("Expected Groovy app build script");
    if (
      process.platform === "win32" &&
      !file.contents.includes("CMAKE_OBJECT_PATH_MAX")
    ) {
      file.contents = file.contents
        .replace(
          /^android \{/m,
          `android {
    externalNativeBuild {
        cmake {
            buildStagingDirectory file(System.getProperty("java.io.tmpdir") + "/bk-" + Integer.toHexString(projectDir.absolutePath.hashCode()))
        }
    }`,
        )
        .replace(
          /defaultConfig\s*\{/,
          `defaultConfig {
        externalNativeBuild { cmake { arguments "-DCMAKE_OBJECT_PATH_MAX=250" } }`,
        );
    }
    if (
      process.env.BOOKLYNN_BUNDLE_DEBUG === "1" &&
      !file.contents.includes("debuggableVariants = []")
    ) {
      file.contents = file.contents.replace(
        /^react \{/m,
        "react {\n    debuggableVariants = []",
      );
    }
    return mod;
  });
};
