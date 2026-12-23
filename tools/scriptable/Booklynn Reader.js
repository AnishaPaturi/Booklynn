const API = "https://accomplished-clarity-production-b8bf7f4b.up.railway.app/api/v1/widgets";
const KEY = "booklynn.widget.token";

const widget = new ListWidget();
let dark = Device.isUsingDarkAppearance();

let ink = new Color(dark ? "#F5EBDD" : "#38271F");
let muted = new Color(dark ? "#B9A99A" : "#806D60");

widget.backgroundColor = new Color(
  dark ? "#211B18" : "#F4EBDD"
);

widget.setPadding(14, 14, 14, 14);
widget.refreshAfterDate = new Date(Date.now() + 15 * 60000);

const family = config.widgetFamily || "medium";

function route(path) {
  return "booklynn://widget?homeWidget=1&route=" +
    encodeURIComponent(path);
}

function text(parent, value, size = 13, bold = false) {
  const label = parent.addText(String(value || ""));
  label.font = bold
    ? Font.semiboldSystemFont(size)
    : Font.systemFont(size);
  label.textColor = ink;
  return label;
}

function caption(parent, value) {
  const label = text(parent, value, 10);
  label.textColor = muted;
  return label;
}

function heading(title) {
  caption(widget, "B O O K L Y N N");
  widget.addSpacer(5);
  text(widget, title, 18, true);
  widget.addSpacer(10);
}

function progress(parent, value) {
  const percentage = Math.max(0, Math.min(100, value || 0));
  const bar = parent.addStack();
  bar.size = new Size(100, 4);
  bar.backgroundColor = new Color("#B8A99A", 0.35);
  bar.cornerRadius = 2;

  if (percentage > 0) {
    const fill = bar.addStack();
    fill.size = new Size(percentage, 4);
    fill.backgroundColor = new Color("#A67C52");
    fill.cornerRadius = 2;
  }

  bar.addSpacer();
}

async function getToken() {
  if (config.runsInApp) {
    const menu = new Alert();
    menu.title = "Booklynn connection";
    menu.addAction("Preview widget");
    menu.addAction("Connect or replace token");
    menu.addDestructiveAction("Forget token");
    menu.addCancelAction("Cancel");

    const action = await menu.presentSheet();

    if (action === -1) return null;

    if (action === 2) {
      if (Keychain.contains(KEY)) Keychain.remove(KEY);
      return null;
    }

    if (action === 1 || !Keychain.contains(KEY)) {
      const prompt = new Alert();
      prompt.title = "Connect Booklynn";
      prompt.message = "Paste the token from Booklynn Settings.";
      prompt.addSecureTextField("Connection token", "");
      prompt.addAction("Connect");
      prompt.addCancelAction("Cancel");

      if (await prompt.presentAlert() !== 0) return null;

      const token = prompt.textFieldValue(0).trim();

      if (!/^[A-Za-z0-9_-]{43}$/.test(token)) {
        throw new Error("Invalid connection token");
      }

      Keychain.set(KEY, token);
    }
  }

  return Keychain.contains(KEY) ? Keychain.get(KEY) : null;
}

async function fetchData(endpoint, token) {
  const request = new Request(API + endpoint);
  request.headers = {
    "X-Widget-Token": token,
    "Accept": "application/json"
  };
  request.timeoutInterval = 15;
  request.onRedirect = () => null;

  const result = await request.loadJSON();
  const status = request.response.statusCode;

  if (status === 401 || status === 403) {
    throw new Error("Reconnect in Scriptable");
  }

  if (status !== 200) {
    throw new Error("Booklynn temporarily unavailable");
  }

  return result;
}

async function main() {
  try {
    const token = await getToken();

    if (!token) {
      heading("Connect Booklynn");
      text(widget, "Run this script to connect your account.");
      return;
    }

    await render(token);
  } catch (error) {
    heading("Booklynn");
    text(widget, "Unable to refresh");
    caption(widget, "Check your connection or token.");
  }
}

async function render(token) {
  const book = await fetchData("/reader", token);

  if (typeof book.dark_theme === "boolean") {
    dark = book.dark_theme;
    ink = new Color(dark ? "#FFFFFF" : "#38271F");
    muted = new Color(dark ? "#B9A99A" : "#806D60");
    widget.backgroundColor = new Color(
      dark ? "#000000" : "#F4EBDD"
    );
  }

  heading("Booklynn Reader");
  widget.url = route("/library");

  if (book.available === false || !book.excerpt) {
    text(widget, "No reading excerpt available");
    caption(widget, "Enable Reader sync in Booklynn Settings.");
    return;
  }

  widget.url = route(
    "/reader/" + encodeURIComponent(book.book_id) +
    "/" + encodeURIComponent(book.file_id) +
    "?title=" + encodeURIComponent(book.title) +
    "&format=" + encodeURIComponent(book.format)
  );

  const title = text(widget, book.title, 13, true);
  title.lineLimit = 1;

  caption(widget, "Page " + book.page_number +
    (book.total_pages ? " / " + book.total_pages : ""));

  widget.addSpacer(8);

  const rawFont = String(args.widgetParameter || "").trim();

  const requestedFont = rawFont
    ? Number(rawFont)
    : 18;

  const fontSize = Number.isFinite(requestedFont)
    ? Math.max(12, Math.min(36, requestedFont))
    : 18;

  const excerpt = text(widget, book.excerpt, fontSize);
  excerpt.lineLimit = family === "large" ? 16 :
                      family === "small" ? 3 : 5;

  widget.addSpacer();
  caption(widget, "Tap to continue reading");
}

await main();

if (config.runsInWidget) {
  Script.setWidget(widget);
} else {
  await widget.presentMedium();
}

Script.complete();