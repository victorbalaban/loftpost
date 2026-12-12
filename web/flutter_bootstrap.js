{{flutter_js}}
{{flutter_build_config}}

// Disable Flutter's auto-generated flutter_service_worker.js so our custom
// web/sw.js (offline cache + Web Push listener) remains the sole Service Worker.
_flutter.loader.load({
  serviceWorkerSettings: null
});
