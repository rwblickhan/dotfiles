import { history } from "@codemirror/commands";
import { EditorState } from "@codemirror/state";
import { EditorView } from "@codemirror/view";
import { helix } from "codemirror-helix-keybindings";

const post = (message) => webkit.messageHandlers.hxClipboard.postMessage(message);

const pendingReads = new Map();
let nextReadID = 0;

Object.defineProperty(navigator, "clipboard", {
  configurable: true,
  value: {
    readText: () =>
      new Promise((resolve) => {
        nextReadID += 1;
        pendingReads.set(nextReadID, resolve);
        post({ type: "read", id: nextReadID });
      }),
    writeText: (text) => {
      post({ type: "copy", text });
      return Promise.resolve();
    },
  },
});

window.clipboardRead = (id, text) => {
  pendingReads.get(id)?.(text);
  pendingReads.delete(id);
};

let view;
let saved = "";

function write() {
  saved = view.state.doc.toString();
  post({ type: "write", text: saved });
}

function quit(cx) {
  if (view.state.doc.toString() === saved) post({ type: "close" });
  else cx.error("unsaved changes (add ! to override)");
}

const typedCommands = [
  {
    name: "write",
    aliases: ["w", "write!", "w!", "update", "u"],
    doc: "Copy the buffer to the clipboard.",
    run: (cx) => {
      write();
      cx.status("Copied to clipboard");
    },
  },
  {
    name: "quit",
    aliases: ["q", "buffer-close", "bc", "bclose"],
    doc: "Close the editor.",
    run: quit,
  },
  {
    name: "quit!",
    aliases: ["q!", "buffer-close!", "bc!", "bclose!"],
    doc: "Close the editor, discarding changes.",
    run: () => post({ type: "close" }),
  },
  {
    name: "write-quit",
    aliases: ["wq", "x", "write-quit!", "wq!", "x!"],
    doc: "Copy the buffer to the clipboard and close the editor.",
    run: () => {
      write();
      post({ type: "close" });
    },
  },
];

const dark = window.matchMedia("(prefers-color-scheme: dark)");

function extensions() {
  return [
    history(),
    helix({
      typedCommands,
      defaultYankRegister: '"',
      documentName: () => "[clipboard]",
    }),
    EditorView.lineWrapping,
    EditorView.theme(
      {
        "&": { height: "100%", backgroundColor: "transparent", color: "var(--fg)" },
        "&.cm-focused": { outline: "none" },
        ".cm-scroller": { fontFamily: "var(--mono)", lineHeight: "1.5" },
        ".cm-content": { padding: "12px 0" },
        ".cm-line": { padding: "0 16px" },
        ".cm-panels": { backgroundColor: "transparent", color: "var(--fg)" },
        ".cm-panels-bottom": { borderTop: "1px solid var(--sep)" },
        ".cm-helix-panel": { fontFamily: "var(--mono)", padding: "4px 12px" },
        ".cm-helix-info": {
          fontFamily: "var(--mono)",
          backgroundColor: "var(--bg)",
          color: "var(--fg)",
          borderColor: "var(--border)",
        },
      },
      { dark: dark.matches },
    ),
  ];
}

view = new EditorView({ parent: document.getElementById("editor") });

window.setText = (text) => {
  saved = text;
  view.setState(EditorState.create({ doc: text, extensions: extensions() }));
  view.focus();
};

window.focusEditor = () => view.focus();

window.setText("");
post({ type: "ready" });
