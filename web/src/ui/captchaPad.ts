// Interactive 3-to-5-Node CAPTCHA Swipe-Connect & Tap-Connect Rune Pad
// Supports single-stroke drag-connect (PC mouse & mobile touch) AND rapid sequential tapping,
// drawing live glowing SVG laser beams + rubber-band tracking beam between connected nodes!

import { nexoAudio } from "../engine/audio";

export interface CaptchaGatePayload {
  puzzleId: string;
  element: string;
  elementLabel: string;
  colorHex: string;
  prompt: string;
  nodes: string[];
  chainLen: number;
  timeLimit: number;
}

export class CaptchaPadController {
  private padEl: HTMLElement;
  private timerFillEl: HTMLElement;
  private badgeEl: HTMLElement;
  private promptEl: HTMLElement;
  private previewEl: HTMLElement;
  private stageEl: HTMLElement;
  private svgEl: SVGSVGElement;
  private nodesEl: HTMLElement;
  private clearBtn: HTMLButtonElement;

  private active = false;
  private chainLen = 3;
  private colorHex = "#22d3ee";
  private selectedIndices: number[] = [];
  private nodeButtons: { el: HTMLButtonElement; text: string }[] = [];
  private isDragging = false;
  private pointerPos: { x: number; y: number } | null = null;
  private onSubmitCallback: ((chain: string[]) => void) | null = null;

  constructor() {
    this.padEl = document.getElementById("captcha-pad")!;
    this.timerFillEl = document.getElementById("captcha-timer-fill")!;
    this.badgeEl = document.getElementById("captcha-badge")!;
    this.promptEl = document.getElementById("captcha-prompt")!;
    this.previewEl = document.getElementById("captcha-preview")!;
    this.stageEl = document.getElementById("captcha-stage")!;
    this.svgEl = document.getElementById("captcha-svg") as unknown as SVGSVGElement;
    this.nodesEl = document.getElementById("captcha-nodes")!;
    this.clearBtn = document.getElementById("btn-captcha-clear") as HTMLButtonElement;

    this.clearBtn.addEventListener("click", () => {
      this.clearSelection();
    });

    window.addEventListener("pointermove", (e) => {
      if (!this.active || !this.isDragging) return;
      const stageRect = this.stageEl.getBoundingClientRect();
      this.pointerPos = {
        x: Math.max(0, Math.min(stageRect.width, e.clientX - stageRect.left)),
        y: Math.max(0, Math.min(stageRect.height, e.clientY - stageRect.top)),
      };
      this.hitTestPointer(e.clientX, e.clientY);
      this.redrawBeams();
    });

    window.addEventListener("pointerup", () => {
      if (!this.isDragging) return;
      this.isDragging = false;
      this.pointerPos = null;
      this.redrawBeams();
    });

    window.addEventListener("resize", () => {
      if (this.active) this.redrawBeams();
    });
  }

  public isOpen(): boolean {
    return this.active;
  }

  public open(payload: CaptchaGatePayload, onSubmit: (chain: string[]) => void): void {
    this.active = true;
    this.chainLen = payload.chainLen;
    this.colorHex = payload.colorHex;
    this.selectedIndices = [];
    this.nodeButtons = [];
    this.isDragging = false;
    this.pointerPos = null;
    this.onSubmitCallback = onSubmit;

    this.padEl.style.borderColor = payload.colorHex;
    this.timerFillEl.style.backgroundColor = payload.colorHex;
    this.timerFillEl.style.width = "100%";
    this.badgeEl.textContent = `${payload.elementLabel} · ${payload.chainLen}连线`;
    this.badgeEl.style.color = payload.colorHex;
    this.promptEl.textContent = payload.prompt;

    this.nodesEl.innerHTML = "";
    this.nodesEl.className = `captcha-nodes ${payload.nodes.length <= 4 ? "cols-2" : "cols-3"}`;

    payload.nodes.forEach((token, idx) => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "rune-node";
      btn.style.setProperty("--node-color", payload.colorHex);
      btn.dataset.nodeIdx = String(idx);
      btn.textContent = token;

      btn.addEventListener("pointerdown", (e) => {
        e.preventDefault();
        if (!this.active) return;
        this.pointerPos = null;
        this.isDragging = true;
        this.selectIndex(idx, true);
      });

      this.nodesEl.appendChild(btn);
      this.nodeButtons.push({ el: btn, text: token });
    });

    this.padEl.classList.remove("hidden");
    this.updateVisuals();
  }

  public close(): void {
    this.active = false;
    this.isDragging = false;
    this.pointerPos = null;
    this.onSubmitCallback = null;
    this.padEl.classList.add("hidden");
    this.svgEl.innerHTML = "";
  }

  public setTimerFraction(frac: number): void {
    if (!this.active) return;
    const clamped = Math.max(0, Math.min(1, frac));
    this.timerFillEl.style.width = `${(clamped * 100).toFixed(1)}%`;
    this.timerFillEl.style.backgroundColor = clamped < 0.28 ? "#f43f5e" : this.colorHex;
  }

  private clearSelection(): void {
    this.selectedIndices = [];
    this.isDragging = false;
    this.pointerPos = null;
    this.updateVisuals();
  }

  private hitTestPointer(clientX: number, clientY: number): void {
    for (let i = 0; i < this.nodeButtons.length; i++) {
      const rect = this.nodeButtons[i].el.getBoundingClientRect();
      const pad = 4;
      if (
        clientX >= rect.left + pad &&
        clientX <= rect.right - pad &&
        clientY >= rect.top + pad &&
        clientY <= rect.bottom - pad
      ) {
        this.selectIndex(i, false);
        break;
      }
    }
  }

  private selectIndex(idx: number, fromDown: boolean): void {
    if (!this.active) return;
    if (fromDown && this.selectedIndices.length > 0 && this.selectedIndices[this.selectedIndices.length - 1] === idx) {
      this.selectedIndices.pop();
      this.isDragging = false;
      this.updateVisuals();
      return;
    }
    if (this.selectedIndices.includes(idx)) return;

    this.selectedIndices.push(idx);
    nexoAudio.playNodeSelect(this.selectedIndices.length);
    this.updateVisuals();

    if (this.selectedIndices.length >= this.chainLen) {
      const chain = this.selectedIndices.map((i) => this.nodeButtons[i].text);
      const cb = this.onSubmitCallback;
      this.active = false;
      this.isDragging = false;
      this.pointerPos = null;
      window.setTimeout(() => {
        this.padEl.classList.add("hidden");
        this.svgEl.innerHTML = "";
        if (cb) cb(chain);
      }, 95);
    }
  }

  private updateVisuals(): void {
    const orderMap = new Map<number, number>();
    this.selectedIndices.forEach((nodeIdx, step) => orderMap.set(nodeIdx, step + 1));

    this.nodeButtons.forEach((rec, idx) => {
      const step = orderMap.get(idx);
      rec.el.innerHTML = "";
      if (step !== undefined) {
        rec.el.classList.add("selected");
        const badge = document.createElement("span");
        badge.className = "rune-step-badge";
        badge.textContent = String(step);
        rec.el.appendChild(badge);
      } else {
        rec.el.classList.remove("selected");
      }
      const txt = document.createElement("span");
      txt.textContent = rec.text;
      rec.el.appendChild(txt);
    });

    if (this.selectedIndices.length > 0) {
      const parts = this.selectedIndices.map((i) => this.nodeButtons[i].text);
      this.previewEl.textContent = `已连 (${parts.length}/${this.chainLen})：${parts.join("  →  ")}`;
    } else {
      this.previewEl.textContent = `请连出 ${this.chainLen} 个正确符文（支持一笔划拖拽或依次点击）`;
    }

    this.redrawBeams();
  }

  private redrawBeams(): void {
    const stageRect = this.stageEl.getBoundingClientRect();
    const pts = this.selectedIndices.map((idx) => {
      const r = this.nodeButtons[idx].el.getBoundingClientRect();
      return {
        x: r.left + r.width / 2 - stageRect.left,
        y: r.top + r.height / 2 - stageRect.top,
      };
    });

    const parts: string[] = [];
    for (let i = 0; i < pts.length - 1; i++) {
      const a = pts[i];
      const b = pts[i + 1];
      parts.push(
        `<line x1="${a.x}" y1="${a.y}" x2="${b.x}" y2="${b.y}" stroke="${this.colorHex}" stroke-width="11" stroke-linecap="round" opacity="0.24" />`,
        `<line x1="${a.x}" y1="${a.y}" x2="${b.x}" y2="${b.y}" stroke="${this.colorHex}" stroke-width="3.5" stroke-linecap="round" opacity="0.88" />`
      );
    }

    // Subtle anchor rings at chained endpoints
    for (const pt of pts) {
      parts.push(
        `<circle cx="${pt.x}" cy="${pt.y}" r="5" fill="${this.colorHex}" opacity="0.55" />`
      );
    }

    // Live rubber-band laser line following cursor/finger only when actively dragged!
    if (this.isDragging && this.pointerPos && pts.length > 0) {
      const last = pts[pts.length - 1];
      const dx = this.pointerPos.x - last.x;
      const dy = this.pointerPos.y - last.y;
      if (dx * dx + dy * dy > 100) {
        parts.push(
          `<line x1="${last.x}" y1="${last.y}" x2="${this.pointerPos.x}" y2="${this.pointerPos.y}" stroke="${this.colorHex}" stroke-width="3" stroke-dasharray="7 6" stroke-linecap="round" opacity="0.78" />`
        );
      }
    }

    this.svgEl.innerHTML = parts.join("");
  }
}
