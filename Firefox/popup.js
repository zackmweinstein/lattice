// The background page completes the save even if this popup closes early.
async function savePaper() {
  const heading = document.querySelector("strong");
  const detail = document.querySelector("p");
  try {
    const [tab] = await browser.tabs.query({currentWindow: true, active: true});
    const response = await browser.runtime.sendMessage({save: tab.id, url: tab.url});
    if (!response?.ok) throw new Error(response?.error || "Try again on the paper’s abstract page.");
    heading.textContent = {
      added: "Saved to Lattice",
      updated: "Updated in Lattice",
      unchanged: "Already in Lattice"
    }[response.action] || "Saved to Lattice";
    detail.textContent = response.title;
    document.querySelector("small").textContent = response.note || "";
    setTimeout(() => window.close(), response.note ? 3300 : 2200);
  } catch (error) {
    heading.textContent = "Couldn’t save paper";
    heading.className = "error";
    detail.textContent = error.message;
  }
}

savePaper();
