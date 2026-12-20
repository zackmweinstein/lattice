async function badge(tabId, text, color) {
  try {
    await browser.action.setBadgeBackgroundColor({tabId, color});
    await browser.action.setBadgeText({tabId, text});
  } catch {
    // Closing a tab while its paper is being saved is harmless.
  }
}

async function save(tabId, url) {
  badge(tabId, "…", "#536dbf");
  try {
    const {paper, note} = await capture(tabId, url);
    let result;
    try {
      result = await browser.runtime.sendNativeMessage("org.lattice.citations", paper);
    } catch {
      throw new Error("Open Lattice on your Mac, choose Connect Firefox, then try again.");
    }
    if (!result?.ok) throw new Error(result?.error || "Lattice didn’t confirm the save. Please try again.");
    await badge(tabId, "✓", "#216b67");
    return {...result, note};
  } catch (error) {
    await badge(tabId, "!", "#ae3851");
    return {ok: false, error: error.message};
  }
}

browser.runtime.onMessage.addListener((request, sender) => {
  if (sender.url === browser.runtime.getURL("popup.html") && Number.isInteger(request?.save)) {
    return save(request.save, request.url);
  }
});
