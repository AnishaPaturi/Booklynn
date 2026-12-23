const API = "https://accomplished-clarity-production-b8bf7f4b.up.railway.app/api/v1/widgets";
const KEY = "booklynn.widget.token";

const widget = new ListWidget();
const dark = Device.isUsingDarkAppearance();

const ink = new Color(dark ? "#F5EBDD" : "#38271F");
const muted = new Color(dark ? "#B9A99A" : "#806D60");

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
  heading("Audiobook Player");
  widget.url = route("/audiobooks");

  const books = await fetchData("/audiobooks", token);

  books.sort((a, b) =>
    new Date(b.lastListenedAt || 0) -
    new Date(a.lastListenedAt || 0)
  );

  const limit = family === "small" ? 1 :
                family === "large" ? 5 : 2;

  if (!books.length) {
    text(widget, "No audiobooks in progress");
    return;
  }

  for (const book of books.slice(0, limit)) {
    const row = widget.addStack();
    row.layoutHorizontally();
    row.centerAlignContent();

    row.url = route(
      "/audiobooks/" + encodeURIComponent(book.id) +
      "/player?autoplay=1"
    );

    const artwork = row.addStack();
    artwork.size = new Size(36, 36);
    artwork.cornerRadius = 6;
    artwork.backgroundColor = new Color(
      dark ? "#60483A" : "#A67C52"
    );

    artwork.centerAlignContent();
    artwork.addSpacer();

    const icon = artwork.addImage(
      SFSymbol.named("headphones").image
    );

    icon.imageSize = new Size(20, 20);
    icon.tintColor = Color.white();

    artwork.addSpacer();
    row.addSpacer(8);

    const details = row.addStack();
    details.layoutVertically();

    const title = text(details, book.title, 12, true);
    title.lineLimit = 1;

    const pct = book.totalDurationMs > 0
      ? Math.max(0, Math.min(
          100, 100 * book.positionMs / book.totalDurationMs
        ))
      : 0;

    const author = caption(
      details,
      (book.author || "") + " - " +
      Math.round(pct) + "%"
    );

    author.lineLimit = 1;

    details.addSpacer(3);
    progress(details, pct);

    row.addSpacer();

    const play = row.addImage(
      SFSymbol.named("play.circle.fill").image
    );

    play.imageSize = new Size(20, 20);
    play.tintColor = ink;

    if (family === "small") {
      widget.url = row.url;
    }

    widget.addSpacer(5);
  }
}

await main();

if (config.runsInWidget) {
  Script.setWidget(widget);
} else {
  await widget.presentMedium();
}

Script.complete();