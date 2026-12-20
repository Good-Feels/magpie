const filter = document.querySelector("#filter");
const options = [...document.querySelectorAll('[role="option"]')];
const output = document.querySelector("#result");
const empty = document.querySelector("#empty");
let matches = [];
let selected = 0;

function select(index) {
  selected = Math.max(0, Math.min(index, matches.length - 1));
  const active = matches[selected];
  for (const option of options) option.setAttribute("aria-selected", String(option === active));
  if (active) filter.setAttribute("aria-activedescendant", active.id);
  else filter.removeAttribute("aria-activedescendant");
  output.textContent = active ? "↑ ↓ Select · Return to try a paste" : "Change your search or reset the demo.";
}

function search() {
  const query = filter.value.trim().toLowerCase();
  matches = options.filter(option => {
    option.hidden = !option.querySelector("span").textContent.toLowerCase().includes(query);
    return !option.hidden;
  });
  empty.hidden = matches.length > 0;
  select(0);
}

function restore(verb) {
  const clip = matches[selected];
  if (!clip) return;
  const payload = clip.querySelector(clip.id === "notes" ? "strong" : "small");
  output.textContent = "Sample " + verb + " → " + payload.textContent;
}

function resetDemo() {
  filter.value = "";
  search();
  filter.focus({preventScroll: true});
}
document.querySelector("#reset").addEventListener("click", resetDemo);
filter.addEventListener("input", search);
filter.addEventListener("keydown", event => {
  if (event.isComposing || event.altKey || event.ctrlKey || event.shiftKey) return;
  if (event.metaKey && event.key !== "Enter") return;
  switch (event.key) {
    case "ArrowDown": select(selected + 1); break;
    case "ArrowUp": select(selected - 1); break;
    case "Enter": restore(event.metaKey ? "copy" : "paste"); break;
    case "Escape": resetDemo(); break;
    default: return;
  }
  event.preventDefault();
});
for (const option of options) {
  option.addEventListener("click", () => {
    select(matches.indexOf(option));
    restore("copy");
    filter.focus({preventScroll: true});
  });
}
search();

const links = [...document.querySelectorAll(".contents a")];
function markChapter() {
  const reading = links.filter(link => document.querySelector(link.hash).getBoundingClientRect().top <= 130);
  const current = window.innerHeight + window.scrollY >= document.documentElement.scrollHeight - 2
    ? links.at(-1) : reading.at(-1) || links[0];
  for (const link of links) {
    if (link === current) link.setAttribute("aria-current", "location");
    else link.removeAttribute("aria-current");
  }
}
window.addEventListener("scroll", markChapter, {passive: true});
markChapter();
