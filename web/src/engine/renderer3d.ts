// Real Three.js WebGL 3D Dark Neon Ancient Temple Runner Renderer for Nexo.
// 100% procedural 3D geometry & glowing neon VFX — zero external texture/model fetches!

import * as THREE from "three";

export interface GateVisualSpec {
  gateIndex: number;
  gateZ: number;
  colorHex: string;
}

export interface LaneItemVisual {
  id: number;
  kind: "coin" | "hurdle";
  laneIndex: number;
  z: number;
  collected: boolean;
  mesh: THREE.Object3D;
}

interface ShardParticle {
  mesh: THREE.Mesh;
  vel: THREE.Vector3;
  rotVel: THREE.Vector3;
  life: number;
  maxLife: number;
}

interface ShockwaveRing {
  mesh: THREE.Mesh;
  life: number;
  maxLife: number;
}

const LANE_X = [-3.3, 0, 3.3];

export class NexoRenderer3D {
  private canvas: HTMLCanvasElement;
  private renderer: THREE.WebGLRenderer;
  private scene: THREE.Scene;
  private camera: THREE.PerspectiveCamera;

  private runnerGroup: THREE.Group;
  private leftLeg: THREE.Mesh;
  private rightLeg: THREE.Mesh;
  private leftArm: THREE.Mesh;
  private rightArm: THREE.Mesh;
  private runnerGlow: THREE.PointLight;

  private titanGroup: THREE.Group;
  private titanCore: THREE.Mesh;

  private dynamicWorld: THREE.Group;
  private trackGroup: THREE.Group;
  private starField: THREE.Points;
  private gateMeshes = new Map<number, { group: THREE.Group; barrier: THREE.Mesh }>();
  private laneItems: LaneItemVisual[] = [];
  private shards: ShardParticle[] = [];
  private shockwaves: ShockwaveRing[] = [];
  private floatingCrystals: { mesh: THREE.Mesh; baseY: number; phase: number }[] = [];

  private camFov = 64;
  private targetFov = 64;
  private camShake = 0;
  private elapsed = 0;

  constructor(canvas: HTMLCanvasElement) {
    this.canvas = canvas;
    this.renderer = new THREE.WebGLRenderer({
      canvas,
      antialias: true,
      powerPreference: "high-performance",
    });
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.18;

    this.scene = new THREE.Scene();
    this.scene.background = new THREE.Color(0x060a16);
    this.scene.fog = new THREE.FogExp2(0x070d1e, 0.0115);

    this.camera = new THREE.PerspectiveCamera(64, window.innerWidth / window.innerHeight, 0.2, 320);
    this.camera.position.set(0, 6.2, 13.5);
    this.camera.lookAt(0, 2.2, -16);

    // Dramatic dark neon temple lighting (balanced readability + neon pop)
    const hemi = new THREE.HemisphereLight(0x88b8ff, 0x162244, 1.55);
    this.scene.add(hemi);

    const keyDir = new THREE.DirectionalLight(0xa8e4ff, 1.65);
    keyDir.position.set(16, 30, 18);
    this.scene.add(keyDir);

    const rimDir = new THREE.DirectionalLight(0xff785a, 1.15);
    rimDir.position.set(-14, 18, 22);
    this.scene.add(rimDir);

    this.trackGroup = new THREE.Group();
    this.scene.add(this.trackGroup);

    this.dynamicWorld = new THREE.Group();
    this.scene.add(this.dynamicWorld);

    this.starField = this.buildStarField();
    this.scene.add(this.starField);

    this.buildStaticTempleBridge();

    const runnerParts = this.buildStylizedRunner();
    this.runnerGroup = runnerParts.group;
    this.leftLeg = runnerParts.leftLeg;
    this.rightLeg = runnerParts.rightLeg;
    this.leftArm = runnerParts.leftArm;
    this.rightArm = runnerParts.rightArm;
    this.runnerGlow = runnerParts.glow;
    this.scene.add(this.runnerGroup);

    const titanParts = this.buildShadowTitan();
    this.titanGroup = titanParts.group;
    this.titanCore = titanParts.core;
    this.scene.add(this.titanGroup);

    window.addEventListener("resize", () => this.handleResize());
  }

  public handleResize(): void {
    const w = window.innerWidth;
    const h = window.innerHeight;
    this.camera.aspect = Math.max(0.2, w / Math.max(1, h));
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(w, h);
  }

  private buildStarField(): THREE.Points {
    const count = 900;
    const positions = new Float32Array(count * 3);
    const colors = new Float32Array(count * 3);
    const palette = [
      new THREE.Color(0x67e8f9),
      new THREE.Color(0x93c5fd),
      new THREE.Color(0xfef08a),
      new THREE.Color(0xfca5a5),
    ];

    for (let i = 0; i < count; i++) {
      positions[i * 3] = (Math.random() - 0.5) * 240;
      positions[i * 3 + 1] = Math.random() * 90 + 4;
      positions[i * 3 + 2] = -Math.random() * 1400 + 80;
      const c = palette[i % palette.length];
      colors[i * 3] = c.r;
      colors[i * 3 + 1] = c.g;
      colors[i * 3 + 2] = c.b;
    }

    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    geo.setAttribute("color", new THREE.BufferAttribute(colors, 3));
    const mat = new THREE.PointsMaterial({
      size: 0.72,
      vertexColors: true,
      transparent: true,
      opacity: 0.85,
    });
    return new THREE.Points(geo, mat);
  }

  private buildStaticTempleBridge(): void {
    const deckMat = new THREE.MeshStandardMaterial({
      color: 0x182542,
      emissive: 0x091327,
      roughness: 0.42,
      metalness: 0.48,
    });
    const pillarMat = new THREE.MeshStandardMaterial({
      color: 0x223052,
      emissive: 0x0a1126,
      roughness: 0.55,
      metalness: 0.35,
    });

    const segLen = 50;
    const segCount = 26; // Covers 1,300 units cleanly!
    const zoneColors = [0x22d3ee, 0x60a5fa, 0xfb7185, 0xfbbf24];

    for (let i = 0; i < segCount; i++) {
      const zCenter = 15 - i * segLen - segLen / 2;
      const zColor = zoneColors[Math.min(3, Math.floor(i / 6))];
      const railMat = new THREE.MeshBasicMaterial({ color: zColor });
      const laneMat = new THREE.MeshBasicMaterial({ color: zColor, transparent: true, opacity: 0.5 });
      const ribMat = new THREE.MeshBasicMaterial({ color: zColor, transparent: true, opacity: 0.24 });

      // Main obsidian bridge deck
      const deck = new THREE.Mesh(new THREE.BoxGeometry(11.6, 1.2, segLen), deckMat);
      deck.position.set(0, -0.6, zCenter);
      this.trackGroup.add(deck);

      // Subtle glowing cross-ribs every 12.5 units for visceral 3D speed sensation!
      for (let r = 0; r < 4; r++) {
        const rz = 15 - i * segLen - r * 12.5 - 6;
        const rib = new THREE.Mesh(new THREE.BoxGeometry(11.0, 0.04, 0.22), ribMat);
        rib.position.set(0, 0.02, rz);
        this.trackGroup.add(rib);
      }

      // Lane divider strips (-1.65 & +1.65 separating 3 lanes at -3.3, 0, +3.3)
      for (const lx of [-1.65, 1.65]) {
        const strip = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.05, segLen), laneMat);
        strip.position.set(lx, 0.03, zCenter);
        this.trackGroup.add(strip);
      }

      // Glowing outer neon rails
      for (const ex of [-5.85, 5.85]) {
        const rail = new THREE.Mesh(new THREE.BoxGeometry(0.28, 0.52, segLen), railMat);
        rail.position.set(ex, 0.28, zCenter);
        this.trackGroup.add(rail);
      }

      // Ancient monolith pillars + floating glowing crystals flanking both sides
      for (const side of [-1, 1]) {
        const px = side * 8.2;
        const pz = zCenter;
        const pillar = new THREE.Mesh(new THREE.BoxGeometry(1.5, 11.5, 1.5), pillarMat);
        pillar.position.set(px, 4.6, pz);
        this.trackGroup.add(pillar);

        const crystalMat = new THREE.MeshBasicMaterial({ color: zColor });
        const crystal = new THREE.Mesh(new THREE.OctahedronGeometry(0.95, 0), crystalMat);
        crystal.position.set(px, 11.6, pz);
        this.trackGroup.add(crystal);
        this.floatingCrystals.push({
          mesh: crystal,
          baseY: 11.6,
          phase: i * 0.7 + (side > 0 ? 1.5 : 0),
        });
      }
    }

    // Iconic Sanctuary Temple Archway right ahead of spawn at Z = -12
    const archGroup = new THREE.Group();
    const archCyan = new THREE.MeshBasicMaterial({ color: 0x22d3ee });
    for (const sx of [-6.4, 6.4]) {
      const col = new THREE.Mesh(new THREE.BoxGeometry(1.4, 10.5, 1.4), pillarMat);
      col.position.set(sx, 5.25, -12);
      archGroup.add(col);
      const glowBar = new THREE.Mesh(new THREE.BoxGeometry(0.24, 9.6, 0.24), archCyan);
      glowBar.position.set(sx * 0.88, 5.25, -11.3);
      archGroup.add(glowBar);
    }
    const lintel = new THREE.Mesh(new THREE.BoxGeometry(14.8, 1.6, 1.6), pillarMat);
    lintel.position.set(0, 10.8, -12);
    archGroup.add(lintel);
    const lintelBeam = new THREE.Mesh(new THREE.BoxGeometry(14.4, 0.28, 1.8), archCyan);
    lintelBeam.position.set(0, 9.9, -12);
    archGroup.add(lintelBeam);
    this.trackGroup.add(archGroup);
  }

  private buildStylizedRunner() {
    const group = new THREE.Group();
    const armorMat = new THREE.MeshStandardMaterial({
      color: 0x38507a,
      emissive: 0x0f1d38,
      roughness: 0.28,
      metalness: 0.62,
    });
    const cyanMat = new THREE.MeshBasicMaterial({ color: 0x38f2ff });

    const torso = new THREE.Mesh(new THREE.BoxGeometry(0.95, 1.25, 0.58), armorMat);
    torso.position.set(0, 1.72, 0);
    group.add(torso);

    // Glowing cyan shoulder stripes + cyber backpack ring
    for (const sx of [-0.46, 0.46]) {
      const pad = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.16, 0.62), cyanMat);
      pad.position.set(sx, 2.28, 0);
      group.add(pad);
    }
    const pack = new THREE.Mesh(new THREE.TorusGeometry(0.32, 0.08, 10, 20), cyanMat);
    pack.position.set(0, 1.78, 0.34);
    group.add(pack);

    const head = new THREE.Mesh(new THREE.BoxGeometry(0.68, 0.68, 0.68), armorMat);
    head.position.set(0, 2.74, 0);
    group.add(head);

    const visor = new THREE.Mesh(new THREE.BoxGeometry(0.56, 0.2, 0.14), cyanMat);
    visor.position.set(0, 2.78, -0.34);
    group.add(visor);

    const legGeo = new THREE.BoxGeometry(0.34, 1.05, 0.36);
    const leftLeg = new THREE.Mesh(legGeo, armorMat);
    leftLeg.position.set(-0.26, 0.62, 0);
    group.add(leftLeg);

    const rightLeg = new THREE.Mesh(legGeo, armorMat);
    rightLeg.position.set(0.26, 0.62, 0);
    group.add(rightLeg);

    const armGeo = new THREE.BoxGeometry(0.26, 0.92, 0.28);
    const leftArm = new THREE.Mesh(armGeo, armorMat);
    leftArm.position.set(-0.68, 1.68, 0);
    group.add(leftArm);

    const rightArm = new THREE.Mesh(armGeo, armorMat);
    rightArm.position.set(0.68, 1.68, 0);
    group.add(rightArm);

    const glow = new THREE.PointLight(0x22d3ee, 2.8, 14);
    glow.position.set(0, 2.0, 0.6);
    group.add(glow);

    group.position.set(0, 0, 0);
    return { group, leftLeg, rightLeg, leftArm, rightArm, glow };
  }

  private buildShadowTitan() {
    const group = new THREE.Group();
    const obsidianMat = new THREE.MeshStandardMaterial({ color: 0x160d1f, roughness: 0.55, metalness: 0.45 });
    const magmaMat = new THREE.MeshBasicMaterial({ color: 0xff3b5c });
    const hornMat = new THREE.MeshBasicMaterial({ color: 0xff7847 });

    const body = new THREE.Mesh(new THREE.BoxGeometry(4.4, 4.8, 3.0), obsidianMat);
    body.position.set(0, 3.8, 0);
    group.add(body);

    const core = new THREE.Mesh(new THREE.OctahedronGeometry(1.45, 1), magmaMat);
    core.position.set(0, 3.9, -1.4);
    group.add(core);

    const head = new THREE.Mesh(new THREE.BoxGeometry(2.8, 2.3, 2.5), obsidianMat);
    head.position.set(0, 7.2, -0.35);
    group.add(head);

    for (const ex of [-0.68, 0.68]) {
      const eye = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.34, 0.24), magmaMat);
      eye.position.set(ex, 7.45, -1.62);
      group.add(eye);
    }

    for (const side of [-1, 1]) {
      const horn = new THREE.Mesh(new THREE.ConeGeometry(0.45, 2.5, 6), hornMat);
      horn.position.set(side * 1.65, 9.0, -0.2);
      horn.rotation.z = side * -0.45;
      group.add(horn);

      const shoulder = new THREE.Mesh(new THREE.BoxGeometry(1.5, 1.8, 1.8), obsidianMat);
      shoulder.position.set(side * 2.85, 5.2, 0);
      group.add(shoulder);
    }

    const titanLight = new THREE.PointLight(0xff3b5c, 5.5, 28);
    titanLight.position.set(0, 5.2, -2.2);
    group.add(titanLight);

    group.position.set(0, 0, 22);
    return { group, core };
  }

  public resetRunVisuals(gates: GateVisualSpec[], spacing: number, startZ: number): LaneItemVisual[] {
    // Clear dynamic gates, coins, hurdles, shards
    while (this.dynamicWorld.children.length > 0) {
      this.dynamicWorld.remove(this.dynamicWorld.children[0]);
    }
    this.gateMeshes.clear();
    this.laneItems = [];
    this.shards = [];
    this.shockwaves = [];

    const postMat = new THREE.MeshStandardMaterial({ color: 0x1b2440, roughness: 0.4, metalness: 0.65 });

    // Spawn 3D neon laser gates matching the Kirino run playlist
    for (const g of gates) {
      const group = new THREE.Group();
      const c = new THREE.Color(g.colorHex);
      const neonMat = new THREE.MeshBasicMaterial({ color: c });

      for (const gx of [-6.0, 6.0]) {
        const post = new THREE.Mesh(new THREE.BoxGeometry(1.1, 8.2, 1.1), postMat);
        post.position.set(gx, 4.1, g.gateZ);
        group.add(post);
      }

      const header = new THREE.Mesh(new THREE.BoxGeometry(13.2, 0.9, 1.0), neonMat);
      header.position.set(0, 8.1, g.gateZ);
      group.add(header);

      const barrierMat = new THREE.MeshBasicMaterial({
        color: c,
        transparent: true,
        opacity: 0.38,
        side: THREE.DoubleSide,
      });
      const barrier = new THREE.Mesh(new THREE.PlaneGeometry(11.0, 7.6), barrierMat);
      barrier.position.set(0, 4.0, g.gateZ);
      group.add(barrier);

      this.dynamicWorld.add(group);
      this.gateMeshes.set(g.gateIndex, { group, barrier });
    }

    // Spawn spinning 3D Golden Rune Coins & dodgeable Crimson Hurdles between gates!
    const coinGeo = new THREE.OctahedronGeometry(0.55, 0);
    const coinMat = new THREE.MeshBasicMaterial({ color: 0xfbbf24 });
    const hurdleGeo = new THREE.BoxGeometry(2.7, 1.15, 0.55);
    const hurdleMat = new THREE.MeshBasicMaterial({ color: 0xf43f5e });

    let nextItemId = 1;
    for (let idx = 0; idx < gates.length; idx++) {
      const segStart = startZ - idx * spacing - 16;
      const coinLane = idx % 3;
      for (let c = 0; c < 3; c++) {
        const cz = segStart - c * 8.5;
        const coin = new THREE.Mesh(coinGeo, coinMat);
        coin.position.set(LANE_X[coinLane], 1.45, cz);
        this.dynamicWorld.add(coin);
        this.laneItems.push({
          id: nextItemId++,
          kind: "coin",
          laneIndex: coinLane,
          z: cz,
          collected: false,
          mesh: coin,
        });
      }

      const hurdleLane = (idx + 1) % 3;
      const hz = segStart - 34;
      const hurdle = new THREE.Mesh(hurdleGeo, hurdleMat);
      hurdle.position.set(LANE_X[hurdleLane], 0.62, hz);
      this.dynamicWorld.add(hurdle);
      this.laneItems.push({
        id: nextItemId++,
        kind: "hurdle",
        laneIndex: hurdleLane,
        z: hz,
        collected: false,
        mesh: hurdle,
      });
    }

    return this.laneItems;
  }

  public shatterGate(gateIndex: number, runnerX: number, runnerZ: number, colorHex: string): void {
    const rec = this.gateMeshes.get(gateIndex);
    let gateZ = runnerZ - 4;
    if (rec) {
      gateZ = rec.barrier.position.z;
      rec.barrier.visible = false;
    }

    this.camShake = 0.65;
    this.targetFov = 84;

    const shardColor = new THREE.Color(colorHex);
    const shardGeo = new THREE.TetrahedronGeometry(0.62, 0);

    for (let i = 0; i < 24; i++) {
      const mat = new THREE.MeshBasicMaterial({
        color: i % 3 === 0 ? 0xffffff : shardColor,
        transparent: true,
        opacity: 1,
      });
      const mesh = new THREE.Mesh(shardGeo, mat);
      mesh.position.set((Math.random() - 0.5) * 9.5, 1 + Math.random() * 6.5, gateZ);
      this.dynamicWorld.add(mesh);
      this.shards.push({
        mesh,
        vel: new THREE.Vector3(
          (Math.random() - 0.5) * 20,
          4 + Math.random() * 12,
          -(14 + Math.random() * 24)
        ),
        rotVel: new THREE.Vector3(Math.random() * 9, Math.random() * 9, Math.random() * 9),
        life: 0,
        maxLife: 0.72,
      });
    }

    // Expanding shockwave ring blasting backward toward the Shadow Titan!
    const ringGeo = new THREE.TorusGeometry(1.4, 0.22, 10, 28);
    const ringMat = new THREE.MeshBasicMaterial({
      color: shardColor,
      transparent: true,
      opacity: 0.92,
    });
    const ring = new THREE.Mesh(ringGeo, ringMat);
    ring.position.set(runnerX, 2.2, runnerZ + 1);
    this.dynamicWorld.add(ring);
    this.shockwaves.push({ mesh: ring, life: 0, maxLife: 0.58 });
  }

  public triggerHitShake(): void {
    this.camShake = 0.95;
  }

  public update(state: {
    dt: number;
    running: boolean;
    runnerX: number;
    runnerY: number;
    runnerZ: number;
    runnerTilt: number;
    speed: number;
    hunterGap: number;
    bulletTime: boolean;
    overdrive: boolean;
  }): void {
    const dt = Math.min(state.dt, 0.08);
    this.elapsed += dt;

    // Hover ambient crystals
    for (const c of this.floatingCrystals) {
      c.mesh.rotation.y += dt * 1.4;
      c.mesh.position.y = c.baseY + Math.sin(this.elapsed * 2.4 + c.phase) * 0.45;
    }

    // Spin collectible coins
    for (const item of this.laneItems) {
      if (!item.collected && item.kind === "coin") {
        item.mesh.rotation.y += dt * 3.8;
        item.mesh.position.y = 1.45 + Math.sin(this.elapsed * 4.5 + item.z) * 0.22;
      }
    }

    // Update flying gate shards
    for (let i = this.shards.length - 1; i >= 0; i--) {
      const s = this.shards[i];
      s.life += dt;
      if (s.life >= s.maxLife) {
        this.dynamicWorld.remove(s.mesh);
        this.shards.splice(i, 1);
        continue;
      }
      s.vel.y -= 26 * dt;
      s.mesh.position.addScaledVector(s.vel, dt);
      s.mesh.rotation.x += s.rotVel.x * dt;
      s.mesh.rotation.y += s.rotVel.y * dt;
      (s.mesh.material as THREE.MeshBasicMaterial).opacity = 1 - s.life / s.maxLife;
    }

    // Update shockwave rings blasting back toward Shadow Titan
    for (let i = this.shockwaves.length - 1; i >= 0; i--) {
      const w = this.shockwaves[i];
      w.life += dt;
      if (w.life >= w.maxLife) {
        this.dynamicWorld.remove(w.mesh);
        this.shockwaves.splice(i, 1);
        continue;
      }
      const p = w.life / w.maxLife;
      const scale = 1 + p * 7.5;
      w.mesh.scale.set(scale, scale, 1);
      w.mesh.position.z += 38 * dt;
      (w.mesh.material as THREE.MeshBasicMaterial).opacity = (1 - p) * 0.9;
    }

    if (state.running) {
      // Animate sprinting limbs
      const strideRate = Math.max(4, state.speed * 0.48);
      const swing = Math.sin(this.elapsed * strideRate) * 0.72;
      this.leftLeg.rotation.x = swing;
      this.rightLeg.rotation.x = -swing;
      this.leftArm.rotation.x = -swing * 0.85;
      this.rightArm.rotation.x = swing * 0.85;

      this.runnerGroup.position.set(state.runnerX, state.runnerY, state.runnerZ);
      this.runnerGroup.rotation.z = state.runnerTilt;
      this.runnerGlow.intensity = state.overdrive ? 5.2 : 2.8;

      // Shadow Titan stalking smoothly behind player!
      const visualGap = Math.max(4.5, state.hunterGap * 0.42);
      const titanBob = Math.sin(this.elapsed * 7.2) * 0.45;
      const titanSway = Math.sin(this.elapsed * 3.4) * 1.15;
      this.titanGroup.rotation.y = 0;
      this.titanGroup.position.set(titanSway, titanBob, state.runnerZ + visualGap);
      this.titanCore.rotation.y += dt * 3.5;
      this.titanCore.rotation.x += dt * 2.1;

      // Dynamic chase camera with FOV surge & trauma shake
      this.targetFov = state.bulletTime ? 54 : state.overdrive ? 82 : 65;
      this.camFov += (this.targetFov - this.camFov) * Math.min(1, dt * 6.5);
      this.camera.fov = this.camFov;
      this.camera.updateProjectionMatrix();

      this.camShake = Math.max(0, this.camShake - dt * 2.4);
      const sx = (Math.random() - 0.5) * this.camShake * 0.75;
      const sy = (Math.random() - 0.5) * this.camShake * 0.75;

      const camZOff = state.bulletTime ? 9.8 : 11.4;
      const camYOff = state.bulletTime ? 5.2 : 6.1;
      this.camera.position.set(state.runnerX * 0.52 + sx, camYOff + sy, state.runnerZ + camZOff);
      this.camera.lookAt(state.runnerX * 0.42, 2.3, state.runnerZ - 18);
    } else {
      // Dramatic Lobby idle camera facing the blazing Shadow Titan under the neon archway!
      this.runnerGroup.position.set(0, 0, 2);
      this.runnerGroup.rotation.z = 0;
      this.leftLeg.rotation.x = 0;
      this.rightLeg.rotation.x = 0;
      this.leftArm.rotation.x = 0;
      this.rightArm.rotation.x = 0;

      this.titanGroup.rotation.y = Math.PI;
      this.titanGroup.position.set(Math.sin(this.elapsed * 0.8) * 1.4, Math.sin(this.elapsed * 2) * 0.35, -24);
      this.titanCore.rotation.y += dt * 2.2;

      this.camera.fov = 62;
      this.camera.updateProjectionMatrix();
      this.camera.position.set(Math.sin(this.elapsed * 0.38) * 3.6, 5.4 + Math.sin(this.elapsed * 0.6) * 0.4, 14.2);
      this.camera.lookAt(0, 2.8, -16);
    }

    this.renderer.render(this.scene, this.camera);
  }
}
