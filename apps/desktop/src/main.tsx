import React from "react";
import ReactDOM from "react-dom/client";
import "./app.css";
import App from "./App";
import { startOverlay } from "./overlayPage";

if (location.hash === "#overlay") startOverlay();
else
  ReactDOM.createRoot(document.getElementById("root") as HTMLElement).render(
    <React.StrictMode>
      <App />
    </React.StrictMode>,
  );
