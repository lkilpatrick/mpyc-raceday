export function replayFrame(replay, seconds) {
  return replay.boats.flatMap((boat) => {
    const samples = boat.points.filter(([at]) => at <= seconds);
    if (!samples.length) return [];
    const [, lat, lon] = samples.at(-1);
    return [{
      ...boat, lat, lon,
      trail: samples.map(([, y, x]) => [y, x]),
      stage: seconds >= boat.finish ? "Finished" : "On course",
    }];
  });
}

export function mountReplays({ $, chart, element, clock, color }, selectedId) {
  const replayFetch = (url) => fetch(url, { signal: AbortSignal.timeout(8000) })
    .then((r) => { if (!r.ok) throw Error("Replay unavailable"); return r.json(); });
  const season = $("replay-season"), race = $("replay-race"), scrubber = $("replay-time");
  const play = $("replay-play"), back = $("replay-back"), forward = $("replay-forward");
  let catalog = [], replay, seconds = 0, timer, selection = 0;
  const pause = () => {
    clearInterval(timer);
    timer = undefined;
    play.textContent = "Play 20×";
  };
  function draw() {
    if (!replay) return;
    const boats = replayFrame(replay, seconds);
    chart({ marks: replay.marks, boats });
    scrubber.value = seconds;
    $("timer").textContent = clock(seconds);
    $("replay-end").textContent = clock(replay.duration);
    back.disabled = seconds === 0;
    forward.disabled = seconds === replay.duration;
    play.disabled = replay.duration === 0;
    $("count").textContent = boats.length + " / " + replay.boats.length + " boats";
    $("board").replaceChildren();
    for (const boat of boats) {
      const row = element("div", "row", "");
      row.style.setProperty("--color", color(boat));
      const name = element("b", "", boat.name);
      name.append(element("small", "", [boat.fleet, boat.stage].filter(Boolean).join(" · ")));
      row.append(element("span", "id", String(boat.id)), name,
        element("span", "", seconds >= boat.finish ? clock(boat.elapsed) : ""));
      $("board").append(row);
    }
  }

  async function open(id) {
    const request = ++selection;
    const entry = catalog.find((item) => item.id === id);
    if (!entry) return;
    pause();
    replay = undefined;
    seconds = 0;
    $("notice").hidden = false;
    $("notice").textContent = "Loading replay…";
    $("replay-controls").hidden = true;
    $("map").replaceChildren();
    $("board").replaceChildren();
    $("count").textContent = "";
    $("title").textContent = entry.title;
    try {
      const data = entry.boats ? entry : await replayFetch("/api/replays?race=" + encodeURIComponent(id));
      if (request !== selection) return;
      if (!data?.boats?.length) throw Error("Replay unavailable");
      replay = data;
      scrubber.max = replay.duration;
      $("kicker").textContent = replay.date + " · " + replay.season;
      $("course").textContent = replay.marks.map((m) => m.code).join(" → ");
      $("notice").hidden = true;
      $("replay-controls").hidden = false;
      $("note").textContent = entry.boats ? "Simulated boats and results." : "Published race positions use anonymous boat numbers.";
      history.replaceState(null, "", "?replays=1&race=" + encodeURIComponent(id));
      draw();
    } catch {
      if (request === selection) $("notice").textContent = "This replay is unavailable.";
    }
  }
  function chooseSeason(current, raceId) {
    race.replaceChildren(...catalog.filter((item) => item.season === current).map((item) =>
      new Option(item.date + " · " + item.title, item.id)));
    if ([...race.options].some((option) => option.value === raceId)) race.value = raceId;
    open(race.value);
  }
  function jump(target) {
    if (!replay) return;
    seconds = Math.min(replay.duration, Math.max(0, target));
    draw();
  }
  play.onclick = () => {
    if (timer) return pause();
    if (!replay) return;
    if (seconds >= replay.duration) jump(0);
    play.textContent = "Pause";
    timer = setInterval(() => {
      jump(seconds + 20);
      if (seconds >= replay.duration) pause();
    }, 1000);
  };
  back.onclick = () => { pause(); jump(seconds - 20); };
  forward.onclick = () => { pause(); jump(seconds + 20); };
  scrubber.oninput = () => { pause(); jump(Number(scrubber.value)); };
  season.onchange = () => chooseSeason(season.value);
  race.onchange = () => open(race.value);

  $("mode").textContent = "Race replays";
  $("delay").hidden = true;
  $("title").textContent = "Race replays";
  $("listTitle").textContent = "Boats";
  $("map").setAttribute("aria-label", "Race course and recorded boat positions");
  $("notice").textContent = "Loading the public archive…";
  $("timerTitle").textContent = "REPLAY CLOCK";
  $("live-link").hidden = false;
  $("demoLink").hidden = false;
  Promise.allSettled([replayFetch("./december-replays.json"), replayFetch("/api/replays")]).then(([demos, real]) => {
    const data = (result) => result.status === "fulfilled" && Array.isArray(result.value) ? result.value : [];
    catalog = [...data(demos), ...data(real)];
    if (!catalog.length) {
      $("notice").textContent = "No public replays are available.";
      return;
    }
    $("replay-picker").hidden = false;
    for (const name of new Set(catalog.map((item) => item.season))) season.add(new Option(name));
    season.value = catalog.find((item) => item.id === selectedId)?.season ?? catalog[0].season;
    chooseSeason(season.value, selectedId);
  });
}
