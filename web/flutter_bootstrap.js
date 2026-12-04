{{flutter_js}}
{{flutter_build_config}}

const loading = document.getElementById('loading');
window.addEventListener('flutter-first-frame', () => loading?.remove(), {once: true});

async function startLolly() {
  if ('serviceWorker' in navigator) {
    const register = async () => {
      await navigator.serviceWorker.register('lolly_worker.js');
      if (navigator.serviceWorker.controller) return;
      await new Promise((resolve) => navigator.serviceWorker.addEventListener(
        'controllerchange', resolve, {once: true}
      ));
    };
    await Promise.race([
      register().catch(() => {}),
      new Promise((resolve) => setTimeout(resolve, 1200)),
    ]);
  }
  await _flutter.loader.load({
    config: {canvasKitBaseUrl: 'canvaskit/', canvasKitVariant: 'full'},
  });
}

startLolly().catch((error) => {
  if (loading) loading.textContent = 'Lolly couldn’t start. Reload this page to try again.';
  console.error(error);
});
