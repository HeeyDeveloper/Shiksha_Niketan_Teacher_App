{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  onEntrypointLoaded: async function(engineInitializer) {
    let appRunner = await engineInitializer.initializeEngine();
    
    // Remove the custom splash screen and auras once Flutter is ready
    const loadingIndicator = document.getElementById('loading-indicator');
    if (loadingIndicator) {
      loadingIndicator.remove();
    }
    
    const bgAuras = document.querySelector('.bg-auras');
    if (bgAuras) {
      bgAuras.remove();
    }
    
    await appRunner.runApp();
  }
});
