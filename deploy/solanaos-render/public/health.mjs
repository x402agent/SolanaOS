const form = document.querySelector("form");
const input = document.querySelector("#api");
const result = document.querySelector("#result");
try {
  input.value = new URLSearchParams(location.search).get("api") || "";
} catch { /* optional convenience only */ }
form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const button = form.querySelector("button");
  button.disabled = true;
  result.textContent = "Checking…";
  try {
    const endpoint = new URL(input.value);
    if (endpoint.protocol !== "https:" || !endpoint.hostname.endsWith(".onrender.com")
        || endpoint.username || endpoint.password || endpoint.port
        || endpoint.pathname !== "/" || endpoint.search || endpoint.hash) {
      throw new Error("Enter the HTTPS root URL of your Render backend.");
    }
    const response = await fetch(new URL("/health", endpoint), {
      credentials: "omit", redirect: "error", signal: AbortSignal.timeout(12000),
    });
    if (!response.ok) throw new Error("Backend did not return a successful health response.");
    const json = await response.json();
    if (json.success !== true || json.data?.status !== "healthy") {
      throw new Error("Backend did not report healthy.");
    }
    result.textContent = "Healthy: Lean control API responded.";
  } catch (error) {
    result.textContent = "Not verified: " + error.message;
  } finally {
    button.disabled = false;
  }
});
