export type Answers = Record<string, string>;
export type State = {
  revision: number;
  step: number;
  complete: boolean;
  answers: Answers;
};
export const steps = [
  "",
  "Welcome",
  "How do you read?",
  "A year in books",
  "Your reading rhythm",
  "Choose your room",
  "Outside your window",
  "A reading companion",
  "Dress the walls",
  "Choose the wood",
  "Set the light",
  "On the shelves",
  "Your reading plant",
  "Name your sanctuary",
  "A room of your own",
  "Your first book",
  "Where are you in the story?",
  "Days of reading each week",
  "A little reminder",
  "What brings you to books?",
  "Choose Your Character",
  "Your reader identity",
  "An invitation",
  "Social discovery",
];
export const choices: Record<number, [string, string[]]> = {
  2: [
    "path",
    [
      "I read books",
      "I listen to books",
      "I read and listen",
      "I’m starting my journey",
    ],
  ],
  5: [
    "room",
    [
      "Vintage Library",
      "Classic Study",
      "Botanical Retreat",
      "Minimal Reading Room",
    ],
  ],
  6: ["season", ["Spring", "Summer", "Autumn", "Winter"]],
  7: ["pet", ["Cat", "Dog", "Rabbit", "No Companion"]],
  8: [
    "wall",
    [
      "Aged parchment",
      "Cream linen",
      "Muted forest",
      "Muted oxblood",
      "Natural stone",
    ],
  ],
  9: ["wood", ["Walnut", "Mahogany", "Antique oak"]],
  10: ["light", ["Warm", "Neutral", "Cool", "Off"]],
  11: [
    "decor",
    [
      "Plant",
      "Candle",
      "Bookends",
      "Photo frame",
      "Ornament",
      "Fairy lights",
      "The Reader",
      "The Storykeeper",
    ],
  ],
  12: ["plant", ["Fern", "Olive", "Remove"]],
  16: ["status", ["TO_READ", "CURRENTLY_READING", "COMPLETED", "DNF"]],
  18: ["reminder", ["Off", "On"]],
  19: [
    "motivation",
    [
      "Relaxation",
      "Entertainment",
      "Learning",
      "Personal growth",
      "Building a reading habit",
      "Exploring new stories",
    ],
  ],
  23: [
    "discovery",
    [
      "Book recommendations",
      "Shared book links",
      "Reading communities",
      "BookTok",
    ],
  ],
};
export const defaults: Answers = {
  goal: "24",
  week: "3",
  avatar: "Cat",
  power: "70",
  time: "19:00",
  days: "Mon|Wed|Fri",
  slot: "1",
  name: "My Sanctuary",
};
for (const [n, [key, list]] of Object.entries(choices))
  if (![11, 19, 23].includes(+n)) defaults[key] = list[0];
defaults.plant = "Remove";
export function toggle(value = "", item: string) {
  const all = value.split("|").filter(Boolean);
  return (
    all.includes(item) ? all.filter((v) => v !== item) : [...all, item]
  ).join("|");
}
export function placements(decor = "") {
  return [
    ...new Set(decor.split("|").filter((id) => choices[11][1].includes(id))),
  ].map((id, i) => ({
    id,
    shelf: Math.floor(i / 4),
    x: (i % 4) * 1.05 - 1.575,
    scale: 1,
    orientation: 0,
  }));
}
export function advance(state: State, draft: Answers, skip = false): State {
  const step = state.step,
    a = { ...draft };
  if (skip)
    for (const key of (
      {
        3: ["goal", "year"],
        7: ["pet"],
        11: ["decor"],
        12: ["plant"],
        15: ["title", "author", "isbn", "edition", "status"],
        17: ["week"],
        18: ["reminder", "days", "time"],
        19: ["motivation"],
        22: ["referral"],
        23: ["discovery"],
      } as Record<number, string[]>
    )[step] || [])
      delete a[key];
  if (step === 3 && a.goal) a.year = String(new Date().getFullYear());
  if (step === 11) a.positions = JSON.stringify(placements(a.decor));
  if (step === 13) a.name = a.name?.trim() || "My Sanctuary";
  if (step === 15 && !skip && (!a.title?.trim() || !a.author?.trim()))
    throw Error("Enter a title and author or skip this step.");
  if (
    step === 18 &&
    a.reminder === "On" &&
    (!a.days || !/^([01]\d|2[0-3]):[0-5]\d$/.test(a.time))
  )
    throw Error("Choose days and a time in HH:MM format.");
  if (
    step === 21 &&
    (!a.display?.trim() ||
      (a.username && !/^[a-z0-9_]{3,24}$/.test(a.username)))
  )
    throw Error(
      "Enter a name. Optional usernames use 3–24 lowercase letters, digits or underscores.",
    );
  return {
    ...state,
    answers: a,
    step:
      step === 3 && !a.goal
        ? 5
        : step === 15 && !a.title
          ? 17
          : Math.min(23, step + 1),
    complete: step === 23,
  };
}
export function previous(s: State) {
  return s.step === 17 && !s.answers.title
    ? 15
    : s.step === 5 && !s.answers.goal
      ? 3
      : Math.max(1, s.step - 1);
}
export const palette = (dark: boolean) =>
  dark
    ? {
        bg: "#18120F",
        paper: "#241B16",
        well: "#1F1713",
        line: "#3A2C24",
        wood: "#362216",
        brass: "#B88E38",
        ink: "#F3ECE1",
        body: "#D8CEC0",
        meta: "#9A8C7C",
        accent: "#A84438",
        green: "#6D8C74",
      }
    : {
        bg: "#F4EFE6",
        paper: "#FBF8F3",
        well: "#EAE2D3",
        line: "#D8CBB7",
        wood: "#7A4E2E",
        brass: "#C29B47",
        ink: "#241812",
        body: "#3A2A22",
        meta: "#7A685A",
        accent: "#6B2D25",
        green: "#384F3E",
      };
