import { commands } from "./bindings";

/** Writes a technical message to the app's own log. Never put card text in it. */
export function report(message: string) {
  commands.report(message).catch(() => {});
}

window.addEventListener("error", (e) => report(`error: ${e.message}`));
window.addEventListener("unhandledrejection", (e) =>
  report(`rejected: ${e.reason}`),
);
