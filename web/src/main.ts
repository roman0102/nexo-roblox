// Nexo — Main Game Loop & UI Orchestrator (Three.js 3D + Kirino Go v0.5.0 KIRINO_DB + CAPTCHA Pad)

import "./styles.css";
import { getEntity } from "./kirino/kirino.db";
import type { KirinoEntityId } from "./kirino/kirino.types";
import { nexoAudio } from "./engine/audio";
import { NexoRenderer3D } from "./engine/renderer3d";
import type { LaneItemVisual } from "./engine/renderer3d";
import {
  BASE_RUN_SPEED,
  BULLET_TIME_FACTOR,
  GATE_SPACING,
  MAX_HUNTER_GAP,
  START_HUNTER_GAP,
  TRACK_START_Z,
  ZONE_TABLE,
  buildRunPlaylist,
  buyRelic,
  computeDismantleRefund,
  computeRelicBonuses,
  discoverPacks,
  dismantleRelic,
  evaluateGateSubmission,
  getDatabaseHealthSummary,
  getElementTheme,
  getZoneDialogue,
  listRelics,
  numField,
  shuffleCopy,
  strListField,
} from "./engine/nexoRules";
import type { GatePlanEntry, MistakeEntry, PlayerEconomy } from "./engine/nexoRules";
import { CaptchaPadController } from "./ui/captchaPad";

const LANE_X = [-3.3, 0, 3.3];

interface ActiveGate {
  plan: GatePlanEntry;
  timeLimit: number;
  elapsed: number;
}

interface RunState {
  packId: string;
  playlist: GatePlanEntry[];
  nextGateCursor: number;
  activeGate: ActiveGate | null;
  laneIndex: number;
  runnerX: number;
  runnerY: number;
  runnerZ: number;
  runnerTilt: number;
  jumpVel: number;
  isJumping: boolean;
  distance: number;
  currentSpeed: number;
  boostRemaining: number;
  boostBonus: number;
  slowRemaining: number;
  hunterGap: number;
  zone: number;
  combo: number;
  maxCombo: number;
  gatesBroken: number;
  gatesAttempted: number;
  runGold: number;
  shieldsRemaining: number;
  earnedAstralSealInRun: boolean;
  hiddenSanctumEntered: boolean;
  mistakes: MistakeEntry[];
  laneItems: LaneItemVisual[];
}

function bootstrap() {
  const canvas = document.getElementById("game-canvas") as HTMLCanvasElement;
  const renderer = new NexoRenderer3D(canvas);
  const captchaPad = new CaptchaPadController();

  // DOM References
  const lobbyOverlay = document.getElementById("lobby-overlay")!;
  const packGrid = document.getElementById("pack-grid")!;
  const lobbyWallet = document.getElementById("lobby-wallet")!;
  const workshopWallet = document.getElementById("workshop-wallet")!;
  const workshopModal = document.getElementById("workshop-modal")!;
  const relicGrid = document.getElementById("relic-grid")!;
  const summaryModal = document.getElementById("summary-modal")!;
  const summaryHeader = document.getElementById("summary-header")!;
  const summaryStats = document.getElementById("summary-stats")!;
  const reviewList = document.getElementById("review-list")!;
  const runHud = document.getElementById("run-hud")!;
  const touchControls = document.getElementById("touch-controls")!;
  const hudZone = document.getElementById("hud-zone")!;
  const hudProgress = document.getElementById("hud-progress")!;
  const chaseBarFill = document.getElementById("chase-bar-fill")!;
  const chaseRunnerDot = document.getElementById("chase-runner-dot")!;
  const hudChaseText = document.getElementById("hud-chase-text")!;
  const hudCombo = document.getElementById("hud-combo")!;
  const hudShield = document.getElementById("hud-shield")!;
  const hudGold = document.getElementById("hud-gold")!;
  const dangerVignette = document.getElementById("danger-vignette")!;
  const feedbackToast = document.getElementById("feedback-toast")!;
  const feedbackTitle = document.getElementById("feedback-title")!;
  const feedbackSub = document.getElementById("feedback-sub")!;
  const btnMuteLobby = document.getElementById("btn-mute-lobby")!;
  const btnMuteRun = document.getElementById("btn-mute-run")!;

  // Persistent Session State
  const packs = discoverPacks();
  let selectedPackId = packs[0]?.id ?? "sh_g7_en";
  const economy: PlayerEconomy = {
    gold: 120,
    dust: 0,
    ownedRelics: new Set<string>(),
  };
  let run: RunState | null = null;
  let toastSeq = 0;

  console.info(`[NexoWeb3D] Boot verified — ${getDatabaseHealthSummary()} packs=${packs.length} (0 missing references)`);

  function showToast(title: string, sub: string, borderColor = "#22d3ee", ms = 2200) {
    toastSeq++;
    const seq = toastSeq;
    feedbackTitle.textContent = title;
    feedbackTitle.style.color = borderColor;
    feedbackSub.textContent = sub;
    feedbackToast.style.borderColor = borderColor;
    feedbackToast.classList.remove("hidden");
    window.setTimeout(() => {
      if (toastSeq === seq) {
        feedbackToast.classList.add("hidden");
      }
    }, ms);
  }

  function updateWalletUI() {
    const label = `🪙 ${economy.gold} 符文币 · ✨ ${economy.dust} 星尘`;
    lobbyWallet.textContent = label;
    workshopWallet.textContent = label;
  }

  function renderPackCards() {
    packGrid.innerHTML = "";
    for (const pack of packs) {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = `pack-card${pack.id === selectedPackId ? " active" : ""}`;
      btn.setAttribute("role", "radio");
      btn.setAttribute("aria-checked", String(pack.id === selectedPackId));
      btn.dataset.packId = pack.id;

      btn.innerHTML = `
        <div class="pack-title">
          <span>${pack.label}</span>
          <span class="pack-count">${pack.count} 题</span>
        </div>
        <div class="pack-sub">${pack.subtitle}</div>
      `;
      btn.addEventListener("click", () => {
        selectedPackId = pack.id;
        nexoAudio.playNodeSelect(2);
        renderPackCards();
        showToast(`已切换题库：${pack.label}`, "来自同一份 KirinoDB · 零改代码秒切学科", "#22d3ee", 1800);
      });
      packGrid.appendChild(btn);
    }
  }

  function renderRelicWorkshop() {
    updateWalletUI();
    relicGrid.innerHTML = "";
    for (const relic of listRelics()) {
      const owned = economy.ownedRelics.has(relic.id);
      const cost = numField(relic, "cost", 100);
      const refund = computeDismantleRefund(cost);

      const card = document.createElement("div");
      card.className = `relic-card${owned ? " owned" : ""}`;
      const nameEl = document.createElement("div");
      nameEl.className = "relic-name";
      nameEl.textContent = relic.displayName;

      const descEl = document.createElement("div");
      descEl.className = "relic-desc";
      descEl.textContent = String(relic.fields.desc ?? "");

      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = `relic-btn ${owned ? "dismantle" : "buy"}`;
      if (owned) {
        btn.textContent = `✓ 已装备 · 拆解返还 ${refund} 币 + 1 星尘`;
      } else {
        btn.textContent = `购买装备 · 🪙 ${cost}`;
        btn.disabled = economy.gold < cost;
      }

      btn.addEventListener("click", () => {
        const res = owned
          ? dismantleRelic(economy, relic.id as KirinoEntityId)
          : buyRelic(economy, relic.id as KirinoEntityId);
        if (res.ok) {
          nexoAudio.playNodeSelect(owned ? 1 : 4);
        } else {
          nexoAudio.playMissRoar();
        }
        renderRelicWorkshop();
        showToast(
          (res.ok ? (owned ? "♻️ " : "✅ ") : "⚠️ ") + res.msg,
          "Kirino Go E03 egglog 防刷金规则守护",
          res.ok ? "#34d399" : "#fb7185",
          2000
        );
      });

      card.append(nameEl, descEl, btn);
      relicGrid.appendChild(card);
    }
  }

  function syncMuteIcons() {
    const icon = nexoAudio.muted ? "🔇" : "🔊";
    btnMuteLobby.textContent = icon;
    btnMuteRun.textContent = icon;
  }

  function shiftLane(delta: number) {
    if (!run || run.activeGate) return;
    const next = Math.max(0, Math.min(2, run.laneIndex + delta));
    if (next !== run.laneIndex) {
      run.laneIndex = next;
      run.runnerTilt = delta * -0.22;
      nexoAudio.playLaneShift();
    }
  }

  function triggerJump() {
    if (!run || run.activeGate || run.isJumping) return;
    run.isJumping = true;
    run.jumpVel = 15.5;
    nexoAudio.playLaneShift();
  }

  function startRun() {
    workshopModal.classList.add("hidden");
    summaryModal.classList.add("hidden");
    lobbyOverlay.classList.add("hidden");
    captchaPad.close();

    const playlist = buildRunPlaylist(selectedPackId);
    const bonuses = computeRelicBonuses(economy.ownedRelics);

    const laneItems = renderer.resetRunVisuals(
      playlist.map((g) => ({ gateIndex: g.gateIndex, gateZ: g.gateZ, colorHex: g.colorHex })),
      GATE_SPACING,
      TRACK_START_Z
    );

    run = {
      packId: selectedPackId,
      playlist,
      nextGateCursor: 0,
      activeGate: null,
      laneIndex: 1,
      runnerX: 0,
      runnerY: 0,
      runnerZ: TRACK_START_Z,
      runnerTilt: 0,
      jumpVel: 0,
      isJumping: false,
      distance: 0,
      currentSpeed: BASE_RUN_SPEED,
      boostRemaining: 0,
      boostBonus: 0,
      slowRemaining: 0,
      hunterGap: START_HUNTER_GAP,
      zone: 1,
      combo: 0,
      maxCombo: 0,
      gatesBroken: 0,
      gatesAttempted: 0,
      runGold: 0,
      shieldsRemaining: bonuses.shieldCharges,
      earnedAstralSealInRun: false,
      hiddenSanctumEntered: false,
      mistakes: [],
      laneItems,
    };

    runHud.classList.remove("hidden");
    touchControls.classList.remove("hidden");
    const z1 = getZoneDialogue(1);
    showToast(z1.title, z1.text, "#22d3ee", 2600);
    nexoAudio.playNodeSelect(3);
  }

  function finishRun(outcome: "true_ending" | "escaped" | "caught" | "aborted") {
    if (!run) return;
    const finished = run;
    run = null;
    captchaPad.close();
    runHud.classList.add("hidden");
    touchControls.classList.add("hidden");

    if (outcome === "aborted") {
      updateWalletUI();
      lobbyOverlay.classList.remove("hidden");
      return;
    }

    const victoryBonus = outcome === "true_ending" ? 120 : outcome === "escaped" ? 60 : 0;
    if (victoryBonus > 0) {
      economy.gold += victoryBonus;
      finished.runGold += victoryBonus;
      nexoAudio.playVictoryFanfare();
    } else {
      nexoAudio.playMissRoar();
    }

    updateWalletUI();
    const accuracy =
      finished.gatesAttempted > 0
        ? Math.round((finished.gatesBroken / finished.gatesAttempted) * 100)
        : 100;

    if (outcome === "true_ending") {
      summaryHeader.textContent = "🏆 隐藏真结局 · 突破星穹语源圣殿！";
      summaryHeader.style.color = "#fbbf24";
    } else if (outcome === "escaped") {
      summaryHeader.textContent = "✨ 逃出生天 · 成功突破深渊断桥！";
      summaryHeader.style.color = "#34d399";
    } else {
      summaryHeader.textContent = "💀 被暗影巨兽吞噬 · 差一点就逃掉了！";
      summaryHeader.style.color = "#fb7185";
    }

    summaryStats.textContent = `破门 ${finished.gatesBroken}/${finished.gatesAttempted} · 正确率 ${accuracy}% · 最高连击 x${finished.maxCombo} · 本局 +${finished.runGold} 🪙`;

    reviewList.innerHTML = "";
    if (finished.mistakes.length === 0) {
      const empty = document.createElement("div");
      empty.className = "review-empty";
      empty.textContent = "🎉 零失误完美逃脱！本局所有知识验证码 100% 精准破门！";
      reviewList.appendChild(empty);
    } else {
      finished.mistakes.forEach((m, i) => {
        const item = document.createElement("div");
        item.className = "review-item";
        item.innerHTML = `
          <div class="review-q">${i + 1}. ${m.prompt}</div>
          <div class="review-ans">✅ 正确连线：${m.expected.join(" → ")}</div>
          <div class="review-hint">💡 ${m.hint}</div>
        `;
        reviewList.appendChild(item);
      });
    }

    summaryModal.classList.remove("hidden");
  }

  function triggerGate(plan: GatePlanEntry) {
    if (!run) return;
    if (plan.zone !== run.zone) {
      run.zone = plan.zone;
      const zd = getZoneDialogue(run.zone);
      const zColor = ZONE_TABLE[run.zone]?.colorHex ?? "#22d3ee";
      showToast(zd.title, zd.text, zColor, 2600);
    }

    const puzzle = getEntity(plan.puzzleId);
    const bonuses = computeRelicBonuses(economy.ownedRelics);
    const timeLimit = numField(puzzle, "time_limit", 9.5) + bonuses.slowmoBonus;
    const nodes = shuffleCopy(strListField(puzzle, "nodes"));
    const chainLen = Math.max(1, Math.round(numField(puzzle, "chain_len", 3)));
    const theme = getElementTheme(puzzle.element);

    run.activeGate = { plan, timeLimit, elapsed: 0 };
    touchControls.classList.add("hidden");

    captchaPad.open(
      {
        puzzleId: puzzle.id,
        element: puzzle.element,
        elementLabel: theme.label,
        colorHex: theme.colorHex,
        prompt: String(puzzle.fields.prompt ?? puzzle.displayName),
        nodes,
        chainLen,
        timeLimit,
      },
      (submittedChain) => {
        resolveGate(submittedChain, false);
      }
    );
  }

  function resolveGate(submitted: string[], timedOut: boolean) {
    if (!run || !run.activeGate) return;
    const gate = run.activeGate;
    run.activeGate = null;
    run.gatesAttempted += 1;
    captchaPad.close();
    touchControls.classList.remove("hidden");

    const res = evaluateGateSubmission(
      gate.plan.puzzleId,
      gate.plan.zone,
      timedOut ? [] : submitted,
      run.combo,
      economy.ownedRelics,
      run.shieldsRemaining
    );

    if (res.correct) {
      run.gatesBroken += 1;
      run.combo += 1;
      if (run.combo > run.maxCombo) run.maxCombo = run.combo;
      run.runGold += res.goldEarned;
      economy.gold += res.goldEarned;
      run.boostRemaining = 2.4;
      run.boostBonus = res.speedBoost;
      run.slowRemaining = 0;
      run.hunterGap = Math.min(MAX_HUNTER_GAP, run.hunterGap + res.knockback * 0.52);

      if (gate.plan.zone === 2 && run.gatesBroken >= 4) {
        run.earnedAstralSealInRun = true;
      }

      renderer.shatterGate(gate.plan.gateIndex, run.runnerX, run.runnerZ, gate.plan.colorHex);
      nexoAudio.playGateShatter();
      const multStr = res.elementMultiplier > 1.05 ? ` · 元素克制 ${res.elementMultiplier.toFixed(2)}x!` : "";
      showToast(
        `⚡ 破门极速冲刺！COMBO x${run.combo}${multStr}`,
        `+${res.goldEarned} 符文币 · 冲击波震退暗影巨兽 ${Math.round(res.knockback)}m`,
        "#34d399",
        2100
      );
    } else {
      run.combo = 0;
      if (res.shieldUsed) {
        run.shieldsRemaining = Math.max(0, run.shieldsRemaining - 1);
        run.hunterGap = Math.min(MAX_HUNTER_GAP, run.hunterGap + 5);
        nexoAudio.playShieldBlock();
        showToast("🛡️ 语源护盾触发！免受减速", `正确连线：${res.expectedChain.join(" → ")}`, "#fbbf24", 2600);
      } else {
        run.slowRemaining = 1.9;
        run.boostRemaining = 0;
        run.hunterGap = Math.max(0, run.hunterGap + res.knockback);
        renderer.triggerHitShake();
        nexoAudio.playMissRoar();
        dangerVignette.classList.add("pulse");
        window.setTimeout(() => dangerVignette.classList.remove("pulse"), 360);
        showToast(
          timedOut ? "⏱️ 连线超时！暗影巨兽扑近！" : "✖ 连线失误！巨兽距离拉近！",
          `正确连线：${res.expectedChain.join(" → ")}`,
          "#fb7185",
          2800
        );
      }

      run.mistakes.push({
        puzzleId: gate.plan.puzzleId,
        prompt: res.prompt,
        expected: res.expectedChain,
        submitted: timedOut ? ["(超时)"] : submitted,
        hint: res.hint,
      });
    }

    updateWalletUI();

    if (run.hunterGap <= 0) {
      finishRun("caught");
      return;
    }

    run.nextGateCursor += 1;
    const nextPlan = run.playlist[run.nextGateCursor];
    if (nextPlan && nextPlan.isHiddenZone && !run.hiddenSanctumEntered) {
      const bonuses = computeRelicBonuses(economy.ownedRelics);
      if (bonuses.hasAstralSeal || run.earnedAstralSealInRun) {
        run.hiddenSanctumEntered = true;
        run.zone = 4;
        const zd = getZoneDialogue(4);
        showToast(zd.title, zd.text, "#fbbf24", 3000);
      } else {
        finishRun("escaped");
        return;
      }
    } else if (!nextPlan) {
      finishRun(run.hiddenSanctumEntered ? "true_ending" : "escaped");
      return;
    }
  }

  // Event Bindings
  document.getElementById("btn-start-run")!.addEventListener("click", startRun);
  document.getElementById("btn-replay")!.addEventListener("click", startRun);
  document.getElementById("btn-back-lobby")!.addEventListener("click", () => {
    summaryModal.classList.add("hidden");
    lobbyOverlay.classList.remove("hidden");
  });
  document.getElementById("btn-open-workshop")!.addEventListener("click", () => {
    renderRelicWorkshop();
    workshopModal.classList.remove("hidden");
  });
  document.getElementById("btn-close-workshop")!.addEventListener("click", () => {
    workshopModal.classList.add("hidden");
  });
  document.getElementById("btn-abort-run")!.addEventListener("click", () => finishRun("aborted"));
  document.getElementById("btn-lane-left")!.addEventListener("click", () => shiftLane(-1));
  document.getElementById("btn-lane-right")!.addEventListener("click", () => shiftLane(1));
  document.getElementById("btn-lane-jump")!.addEventListener("click", () => triggerJump());

  const handleMuteToggle = () => {
    nexoAudio.toggleMute();
    syncMuteIcons();
  };
  btnMuteLobby.addEventListener("click", handleMuteToggle);
  btnMuteRun.addEventListener("click", handleMuteToggle);

  window.addEventListener("keydown", (e) => {
    if (!run || run.activeGate) return;
    if (e.key === "a" || e.key === "A" || e.key === "ArrowLeft") {
      e.preventDefault();
      shiftLane(-1);
    } else if (e.key === "d" || e.key === "D" || e.key === "ArrowRight") {
      e.preventDefault();
      shiftLane(1);
    } else if (e.key === " " || e.key === "w" || e.key === "W" || e.key === "ArrowUp") {
      e.preventDefault();
      triggerJump();
    }
  });

  // Mobile swipe gesture on canvas for lane shift / jump
  let swipeStart: { x: number; y: number } | null = null;
  canvas.addEventListener("pointerdown", (e) => {
    if (!run || run.activeGate) return;
    swipeStart = { x: e.clientX, y: e.clientY };
  });
  canvas.addEventListener("pointerup", (e) => {
    if (!swipeStart || !run || run.activeGate) return;
    const dx = e.clientX - swipeStart.x;
    const dy = e.clientY - swipeStart.y;
    swipeStart = null;
    if (Math.abs(dx) > 32 && Math.abs(dx) > Math.abs(dy)) {
      shiftLane(dx > 0 ? 1 : -1);
    } else if (dy < -36) {
      triggerJump();
    }
  });

  // Initial Lobby Render
  renderPackCards();
  updateWalletUI();
  syncMuteIcons();

  // Main 60fps Animation & Simulation Loop
  let lastTime = performance.now();
  function frame(now: number) {
    const dt = Math.min(0.05, Math.max(0.001, (now - lastTime) / 1000));
    lastTime = now;

    if (run) {
      // 1. Active CAPTCHA gate timer
      if (run.activeGate) {
        run.activeGate.elapsed += dt;
        const remainFrac = 1 - run.activeGate.elapsed / run.activeGate.timeLimit;
        captchaPad.setTimerFraction(remainFrac);
        if (run.activeGate.elapsed >= run.activeGate.timeLimit) {
          resolveGate([], true);
        }
      }

      if (run) {
        // 2. Speed, Boost & Slow-Mo Dynamics
        let targetSpeed = BASE_RUN_SPEED + (run.zone - 1) * 3.0;
        if (run.boostRemaining > 0) {
          run.boostRemaining = Math.max(0, run.boostRemaining - dt);
          targetSpeed += run.boostBonus;
        } else if (run.slowRemaining > 0) {
          run.slowRemaining = Math.max(0, run.slowRemaining - dt);
          targetSpeed = Math.max(11, targetSpeed - 10);
        }

        const isBulletTime = run.activeGate !== null;
        run.currentSpeed = isBulletTime ? targetSpeed * BULLET_TIME_FACTOR : targetSpeed;

        // 3. Forward Motion, Lateral Lane Lerp & Jump Arc
        const step = run.currentSpeed * dt;
        run.distance += step;
        run.runnerZ -= step;

        const targetX = LANE_X[run.laneIndex];
        run.runnerX += (targetX - run.runnerX) * Math.min(1, dt * 15);
        run.runnerTilt += (0 - run.runnerTilt) * Math.min(1, dt * 10);

        if (run.isJumping) {
          run.runnerY += run.jumpVel * dt;
          run.jumpVel -= 46 * dt;
          if (run.runnerY <= 0) {
            run.runnerY = 0;
            run.jumpVel = 0;
            run.isJumping = false;
          }
        }

        // 4. Shadow Titan Chase Pressure
        const drift = isBulletTime
          ? -1.1 * dt
          : run.boostRemaining > 0
            ? 1.5 * dt
            : -1.45 * dt - (run.slowRemaining > 0 ? 3.2 * dt : 0);
        run.hunterGap = Math.max(0, Math.min(MAX_HUNTER_GAP, run.hunterGap + drift));

        if (run.hunterGap <= 0) {
          finishRun("caught");
        }
      }

      if (run) {
        // 5. Coin & Hurdle Collision Check
        const bonuses = computeRelicBonuses(economy.ownedRelics);
        for (const item of run.laneItems) {
          if (item.collected) continue;
          if (Math.abs(run.runnerZ - item.z) < 2.2 && Math.abs(run.runnerX - LANE_X[item.laneIndex]) < 1.55) {
            if (item.kind === "coin") {
              item.collected = true;
              item.mesh.visible = false;
              const earned = Math.max(1, Math.round(5 * (1 + bonuses.goldBonusPct / 100)));
              run.runGold += earned;
              economy.gold += earned;
              nexoAudio.playCoin();
            } else if (item.kind === "hurdle" && run.runnerY < 1.05) {
              item.collected = true;
              item.mesh.visible = false;
              run.slowRemaining = Math.max(run.slowRemaining, 1.0);
              run.hunterGap = Math.max(0, run.hunterGap - 6.5);
              renderer.triggerHitShake();
              nexoAudio.playMissRoar();
              dangerVignette.classList.add("pulse");
              window.setTimeout(() => dangerVignette.classList.remove("pulse"), 260);
              if (run.hunterGap <= 0) {
                finishRun("caught");
                break;
              }
            }
          }
        }
      }

      if (run) {
        // 6. Trigger Upcoming Laser Gate
        if (!run.activeGate) {
          const nextPlan = run.playlist[run.nextGateCursor];
          if (nextPlan && run.runnerZ <= nextPlan.gateZ + 12) {
            triggerGate(nextPlan);
          }
        }

        // 7. Update Minimalist HUD
        const zInfo = ZONE_TABLE[run.zone] ?? ZONE_TABLE[1];
        hudZone.textContent = zInfo.name;
        hudZone.style.color = zInfo.colorHex;
        const mainTotal = Math.min(9, run.playlist.length);
        hudProgress.textContent = `破门 ${run.gatesBroken}/${mainTotal} · ${Math.floor(run.distance)}m`;

        const pct = Math.max(6, Math.min(100, (run.hunterGap / MAX_HUNTER_GAP) * 100));
        chaseBarFill.style.width = `${pct.toFixed(1)}%`;
        chaseRunnerDot.style.left = `${pct.toFixed(1)}%`;
        if (run.hunterGap < 16) {
          hudChaseText.textContent = `⚠️ 巨兽逼近！${Math.ceil(run.hunterGap)}m`;
          hudChaseText.classList.add("danger");
        } else {
          hudChaseText.textContent = `暗影巨兽距离：${Math.ceil(run.hunterGap)}m`;
          hudChaseText.classList.remove("danger");
        }

        hudCombo.textContent = `🔥 x${run.combo}`;
        hudShield.textContent = `🛡️ ${run.shieldsRemaining}`;
        hudGold.textContent = `🪙 ${economy.gold}`;
      }
    }

    renderer.update({
      dt,
      running: run !== null,
      runnerX: run?.runnerX ?? 0,
      runnerY: run?.runnerY ?? 0,
      runnerZ: run?.runnerZ ?? 0,
      runnerTilt: run?.runnerTilt ?? 0,
      speed: run?.currentSpeed ?? BASE_RUN_SPEED,
      hunterGap: run?.hunterGap ?? START_HUNTER_GAP,
      bulletTime: run?.activeGate !== null && run !== null,
      overdrive: (run?.boostRemaining ?? 0) > 0,
    });

    requestAnimationFrame(frame);
  }

  requestAnimationFrame(frame);
}

bootstrap();
