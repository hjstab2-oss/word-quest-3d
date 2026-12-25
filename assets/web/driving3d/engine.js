import * as THREE from './vendor/three.module.min.js';
import { RoomEnvironment } from './vendor/RoomEnvironment.js';
import {
  createDracoGltfLoader,
  applyCarPaint,
  setupSpinWheels,
  collectBrakeMaterials,
  setBrakeLights,
  buildGroundContactShadow,
} from './shared_car_utils.js';

function postBridge(payload) {
  try {
    if (window.GameBridge && window.GameBridge.postMessage) {
      window.GameBridge.postMessage(JSON.stringify(payload));
    }
  } catch (_) {}
}

const canvas = document.getElementById('gameCanvas');
const loadingOverlay = document.getElementById('loadingOverlay');
const loadingText = document.getElementById('loadingText');

let renderer;
try {
  renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    powerPreference: 'high-performance',
  });
} catch (err) {
  postBridge({ type: 'error', message: 'WebGL init failed: ' + err.message });
  throw err;
}

renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 0.94;
renderer.outputColorSpace = THREE.SRGBColorSpace;

const scene = new THREE.Scene();
const pmrem = new THREE.PMREMGenerator(renderer);
const studioEnv = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
scene.environment = studioEnv;
scene.environmentIntensity = 0.62;

const camera = new THREE.PerspectiveCamera(54, 1, 0.2, 260);
camera.position.set(0, 3.85, 7.6);
camera.lookAt(0, 1.35, -18);

const { gltfLoader } = createDracoGltfLoader();

// ---------------------------------------------------------------------------
// Global Game State (driven by Flutter via window.initDriving3D / JS API)
// ---------------------------------------------------------------------------
const STATE = {
  initialized: false,
  readySent: false,
  theme: 'desert', // desert | bridge | night
  ageMode: 'standard', // standard | early_kids
  gameMode: 'highway', // highway | radar
  laneCount: 3,
  laneWidth: 3.35,
  currentLane: 1,
  playerX: 0,
  targetX: 0,
  rollAngle: 0,
  yawSteer: 0,
  speedMultiplier: 1.0,
  baseSpeed: 28.0, // world meters / sec
  currentSpeed: 28.0,
  isBraking: false,
  turboTimer: 0,
  studyPaused: false,
  studyTimer: 0,
  lastSpeedReport: 0,
  lastReportedKmh: -1,
  radarTargetLane: 1,
  radarAction: 'straight',
  radarSpeedFactor: 1.0,
};

function laneCenterX(laneIndex) {
  const half = (STATE.laneCount - 1) * 0.5;
  return (laneIndex - half) * STATE.laneWidth;
}

// ---------------------------------------------------------------------------
// Scene Lighting & Environment Builders (Desert / River Bridge / Night City)
// ---------------------------------------------------------------------------
const hemiLight = new THREE.HemisphereLight(0xf8fafc, 0x475569, 0.95);
scene.add(hemiLight);

const sunLight = new THREE.DirectionalLight(0xfffcf2, 1.45);
sunLight.position.set(16, 28, 18);
scene.add(sunLight);

const rimLight = new THREE.DirectionalLight(0x93c5fd, 0.55);
rimLight.position.set(-14, 10, -18);
scene.add(rimLight);

const envGroup = new THREE.Group();
scene.add(envGroup);

let roadTexture = null;
let roadMesh = null;
let riverMesh = null;
let sceneryItems = []; // { obj, loopLength }
let speedLinesGroup = null;
let speedLineMat = null;

function buildRoadTexture(laneCount, isNight) {
  const c = document.createElement('canvas');
  c.width = 512;
  c.height = 512;
  const ctx = c.getContext('2d');

  // Textured asphalt
  ctx.fillStyle = isNight ? '#1b202b' : '#2e3440';
  ctx.fillRect(0, 0, 512, 512);

  // Subtle grain speckles
  for (let i = 0; i < 1600; i++) {
    const gx = (i * 73) % 512;
    const gy = (i * 197) % 512;
    ctx.fillStyle = i % 2 === 0 ? 'rgba(255,255,255,0.035)' : 'rgba(0,0,0,0.08)';
    ctx.fillRect(gx, gy, 3, 6);
  }

  // Yellow shoulder lines
  ctx.fillStyle = '#facc15';
  ctx.fillRect(14, 0, 10, 512);
  ctx.fillRect(488, 0, 10, 512);

  // Crisp dashed white lane dividers
  ctx.fillStyle = isNight ? 'rgba(248, 250, 252, 0.85)' : '#f8fafc';
  for (let i = 1; i < laneCount; i++) {
    const x = Math.round((512 / laneCount) * i) - 5;
    for (let y = 24; y < 512; y += 128) {
      ctx.fillRect(x, y, 10, 68);
    }
  }

  const tex = new THREE.CanvasTexture(c);
  tex.wrapS = THREE.RepeatWrapping;
  tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(1, 28);
  tex.anisotropy = 4;
  return tex;
}

function buildSkyBackdrop(topHex, midHex, botHex) {
  const c = document.createElement('canvas');
  c.width = 64;
  c.height = 256;
  const ctx = c.getContext('2d');
  const g = ctx.createLinearGradient(0, 0, 0, 256);
  g.addColorStop(0.0, topHex);
  g.addColorStop(0.55, midHex);
  g.addColorStop(1.0, botHex);
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 64, 256);
  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function buildPalmTree(trunkMat, frondMat) {
  const g = new THREE.Group();
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.16, 0.28, 5.2, 7), trunkMat);
  trunk.position.y = 2.6;
  g.add(trunk);

  for (let i = 0; i < 6; i++) {
    const angle = (i / 6) * Math.PI * 2;
    const frond = new THREE.Mesh(new THREE.ConeGeometry(0.45, 2.5, 4), frondMat);
    frond.position.set(Math.cos(angle) * 0.9, 5.15, Math.sin(angle) * 0.9);
    frond.rotation.z = -Math.cos(angle) * 1.1;
    frond.rotation.x = Math.sin(angle) * 1.1;
    g.add(frond);
  }
  return g;
}

function buildStreetLamp(poleMat, bulbMat, poolMat, side) {
  const g = new THREE.Group();
  const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.09, 0.13, 7.6, 6), poleMat);
  pole.position.y = 3.8;
  g.add(pole);

  const arm = new THREE.Mesh(new THREE.BoxGeometry(2.2, 0.12, 0.12), poleMat);
  arm.position.set(-side * 1.0, 7.5, 0);
  g.add(arm);

  const bulb = new THREE.Mesh(new THREE.BoxGeometry(0.6, 0.18, 0.35), bulbMat);
  bulb.position.set(-side * 1.9, 7.35, 0);
  g.add(bulb);

  const pool = new THREE.Mesh(new THREE.CircleGeometry(3.1, 16), poolMat);
  pool.rotation.x = -Math.PI / 2;
  pool.position.set(-side * 2.2, 0.03, 0);
  g.add(pool);
  return g;
}

function buildEnvironment(theme, laneCount) {
  while (envGroup.children.length > 0) {
    envGroup.remove(envGroup.children[0]);
  }
  sceneryItems = [];
  riverMesh = null;

  const isNight = theme === 'night';
  const isBridge = theme === 'bridge';
  const roadWidth = laneCount * STATE.laneWidth + 1.4;
  const roadLen = 280;

  if (theme === 'desert') {
    scene.background = buildSkyBackdrop('#1d6fd8', '#68b5f8', '#fde68a');
    scene.fog = new THREE.Fog('#e6cf98', 58, 195);
    scene.environmentIntensity = 0.68;
    hemiLight.color.set('#fffbeb');
    hemiLight.groundColor.set('#c29558');
    hemiLight.intensity = 1.05;
    sunLight.color.set('#fff7d6');
    sunLight.intensity = 1.55;
  } else if (isBridge) {
    scene.background = buildSkyBackdrop('#1e3a8a', '#f97316', '#fde047');
    scene.fog = new THREE.Fog('#e69d72', 58, 195);
    scene.environmentIntensity = 0.64;
    hemiLight.color.set('#ffedd5');
    hemiLight.groundColor.set('#1e3a5f');
    hemiLight.intensity = 0.95;
    sunLight.color.set('#ffbe76');
    sunLight.intensity = 1.40;
  } else {
    scene.background = buildSkyBackdrop('#030712', '#0f172a', '#1e293b');
    scene.fog = new THREE.Fog('#0b1325', 48, 175);
    scene.environmentIntensity = 0.42;
    hemiLight.color.set('#93c5fd');
    hemiLight.groundColor.set('#0f172a');
    hemiLight.intensity = 0.62;
    sunLight.color.set('#cbd5e1');
    sunLight.intensity = 0.72;
  }

  // Main scrolling asphalt road
  roadTexture = buildRoadTexture(laneCount, isNight);
  roadMesh = new THREE.Mesh(
    new THREE.PlaneGeometry(roadWidth, roadLen),
    new THREE.MeshStandardMaterial({
      map: roadTexture,
      roughness: isNight ? 0.48 : 0.72,
      metalness: isNight ? 0.14 : 0.05,
    }),
  );
  roadMesh.rotation.x = -Math.PI / 2;
  roadMesh.position.set(0, 0, -roadLen * 0.42);
  envGroup.add(roadMesh);

  // Steel 3D Guardrails along both highway edges
  const railMat = new THREE.MeshStandardMaterial({
    color: isNight ? 0x64748b : 0x94a3b8,
    metalness: 0.68,
    roughness: 0.32,
  });
  const railEdge = roadWidth * 0.5 + 0.35;
  for (const side of [-1, 1]) {
    const rail = new THREE.Mesh(new THREE.BoxGeometry(0.22, 0.55, roadLen), railMat);
    rail.position.set(side * railEdge, 0.52, -roadLen * 0.42);
    envGroup.add(rail);
  }

  // Terrain / Water flanking both sides
  if (theme === 'desert') {
    const sandMat = new THREE.MeshStandardMaterial({
      color: 0xd9a864,
      roughness: 0.92,
      metalness: 0.0,
    });
    const ground = new THREE.Mesh(new THREE.PlaneGeometry(240, roadLen), sandMat);
    ground.rotation.x = -Math.PI / 2;
    ground.position.set(0, -0.05, -roadLen * 0.42);
    envGroup.add(ground);

    // Distant desert dunes + scrolling Iraqi date palms
    const trunkMat = new THREE.MeshStandardMaterial({ color: 0x7c4a25, roughness: 0.9 });
    const frondMat = new THREE.MeshStandardMaterial({ color: 0x2f8540, roughness: 0.7 });
    const duneMat = new THREE.MeshStandardMaterial({ color: 0xc9934c, roughness: 0.95 });

    const loopLen = 216;
    for (let i = 0; i < 12; i++) {
      const z = -i * 18;
      for (const side of [-1, 1]) {
        const palm = buildPalmTree(trunkMat, frondMat);
        palm.position.set(side * (railEdge + 2.6 + (i % 3) * 1.4), 0, z);
        envGroup.add(palm);
        sceneryItems.push({ obj: palm, loopLen });

        if (i % 2 === 0) {
          const dune = new THREE.Mesh(new THREE.ConeGeometry(8 + (i % 4) * 3, 4.5, 6), duneMat);
          dune.scale.set(1.8, 0.5, 1.5);
          dune.position.set(side * (railEdge + 18 + (i % 3) * 6), 0.4, z - 6);
          envGroup.add(dune);
          sceneryItems.push({ obj: dune, loopLen });
        }
      }
    }
  } else if (isBridge) {
    const waterMat = new THREE.MeshStandardMaterial({
      color: 0x0ea5e9,
      roughness: 0.22,
      metalness: 0.48,
    });
    riverMesh = new THREE.Mesh(new THREE.PlaneGeometry(280, roadLen), waterMat);
    riverMesh.rotation.x = -Math.PI / 2;
    riverMesh.position.set(0, -3.4, -roadLen * 0.42);
    envGroup.add(riverMesh);

    // Concrete deck underside + scrolling overhead steel bridge trusses & pillars
    const deck = new THREE.Mesh(
      new THREE.BoxGeometry(roadWidth + 1.4, 0.7, roadLen),
      new THREE.MeshStandardMaterial({ color: 0x64748b, roughness: 0.8 }),
    );
    deck.position.set(0, -0.38, -roadLen * 0.42);
    envGroup.add(deck);

    const trussMat = new THREE.MeshStandardMaterial({
      color: 0xd97706,
      metalness: 0.55,
      roughness: 0.35,
    });
    const pillarMat = new THREE.MeshStandardMaterial({ color: 0x94a3b8, roughness: 0.75 });
    const loopLen = 216;
    for (let i = 0; i < 9; i++) {
      const z = -i * 24;
      const arch = new THREE.Group();
      for (const side of [-1, 1]) {
        const col = new THREE.Mesh(new THREE.BoxGeometry(0.42, 7.4, 0.42), trussMat);
        col.position.set(side * (railEdge + 0.5), 3.7, 0);
        arch.add(col);
        const pier = new THREE.Mesh(new THREE.BoxGeometry(1.1, 3.6, 1.2), pillarMat);
        pier.position.set(side * (railEdge + 0.3), -2.0, 0);
        arch.add(pier);
      }
      const cross = new THREE.Mesh(new THREE.BoxGeometry((railEdge + 0.7) * 2, 0.45, 0.45), trussMat);
      cross.position.set(0, 7.4, 0);
      arch.add(cross);
      arch.position.z = z;
      envGroup.add(arch);
      sceneryItems.push({ obj: arch, loopLen });
    }
  } else {
    // Night City: dark floor + warm streetlamps + glowing distant city towers
    const ground = new THREE.Mesh(
      new THREE.PlaneGeometry(260, roadLen),
      new THREE.MeshStandardMaterial({ color: 0x0b1120, roughness: 0.9 }),
    );
    ground.rotation.x = -Math.PI / 2;
    ground.position.set(0, -0.05, -roadLen * 0.42);
    envGroup.add(ground);

    const poleMat = new THREE.MeshStandardMaterial({ color: 0x475569, metalness: 0.7, roughness: 0.3 });
    const bulbMat = new THREE.MeshBasicMaterial({ color: 0xfef08a });
    const poolMat = new THREE.MeshBasicMaterial({
      color: 0xfde047,
      transparent: true,
      opacity: 0.14,
      depthWrite: false,
      blending: THREE.AdditiveBlending,
    });
    const towerMat = new THREE.MeshStandardMaterial({
      color: 0x1e293b,
      emissive: 0x0f172a,
      roughness: 0.6,
    });
    const winMat = new THREE.MeshBasicMaterial({ color: 0xfef08a });

    const loopLen = 220;
    for (let i = 0; i < 10; i++) {
      const z = -i * 22;
      for (const side of [-1, 1]) {
        const lamp = buildStreetLamp(poleMat, bulbMat, poolMat, side);
        lamp.position.set(side * (railEdge + 0.9), 0, z);
        envGroup.add(lamp);
        sceneryItems.push({ obj: lamp, loopLen });

        const h = 11 + ((i * 7 + (side > 0 ? 5 : 2)) % 18);
        const tower = new THREE.Group();
        const body = new THREE.Mesh(new THREE.BoxGeometry(5.5, h, 5.5), towerMat);
        body.position.y = h * 0.5;
        tower.add(body);
        // Lit window bands
        for (let wy = 3; wy < h - 1.5; wy += 3.2) {
          const band = new THREE.Mesh(new THREE.BoxGeometry(5.62, 0.55, 4.2), winMat);
          band.position.y = wy;
          tower.add(band);
        }
        tower.position.set(side * (railEdge + 11 + (i % 3) * 4), 0, z - 8);
        envGroup.add(tower);
        sceneryItems.push({ obj: tower, loopLen });
      }
    }
  }

  // Radial speed-lines group (visible only during Turbo)
  speedLinesGroup = new THREE.Group();
  speedLineMat = new THREE.MeshBasicMaterial({
    color: 0x7dd3fc,
    transparent: true,
    opacity: 0.0,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
  });
  for (let i = 0; i < 14; i++) {
    const angle = (i / 14) * Math.PI * 2;
    const streak = new THREE.Mesh(new THREE.BoxGeometry(0.06, 0.06, 4.5), speedLineMat);
    streak.position.set(Math.cos(angle) * 4.4, 2.2 + Math.sin(angle) * 2.2, -4 - (i % 4) * 3);
    speedLinesGroup.add(streak);
  }
  envGroup.add(speedLinesGroup);
}

// ---------------------------------------------------------------------------
// Player 3D Car (Active Car + Nitro Flames + Night Headlight Cones + Brake Flare)
// ---------------------------------------------------------------------------
const playerGroup = new THREE.Group();
scene.add(playerGroup);

let playerModelRoot = null;
let playerWheels = [];
let playerBrakeMats = [];
let nitroFlameL = null;
let nitroFlameR = null;
let headlightCones = null;
let shieldDome = null;

function buildPlayerAttachments() {
  // Ground contact shadow
  playerGroup.add(buildGroundContactShadow(2.35, 5.1));

  // Blue/Orange 3D Nitro Exhaust Flame Cones
  const flameGeo = new THREE.ConeGeometry(0.22, 1.55, 10);
  flameGeo.rotateX(Math.PI / 2);
  const flameMatL = new THREE.MeshBasicMaterial({
    color: 0x38bdf8,
    transparent: true,
    opacity: 0.0,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  });
  const flameMatR = new THREE.MeshBasicMaterial({
    color: 0xf97316,
    transparent: true,
    opacity: 0.0,
    blending: THREE.AdditiveBlending,
    depthWrite: false,
  });
  nitroFlameL = new THREE.Mesh(flameGeo, flameMatL);
  nitroFlameL.position.set(-0.56, 0.34, 2.75);
  nitroFlameR = new THREE.Mesh(flameGeo, flameMatR);
  nitroFlameR.position.set(0.56, 0.34, 2.75);
  playerGroup.add(nitroFlameL, nitroFlameR);

  // Night-mode forward 3D headlight cones
  headlightCones = new THREE.Group();
  const coneMat = new THREE.MeshBasicMaterial({
    color: 0xfff8c4,
    transparent: true,
    opacity: 0.19,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    side: THREE.DoubleSide,
  });
  const hGeo = new THREE.ConeGeometry(1.75, 13.5, 16, 1, true);
  hGeo.rotateX(Math.PI / 2);
  const hcL = new THREE.Mesh(hGeo, coneMat);
  hcL.position.set(-0.68, 0.56, -8.8);
  const hcR = new THREE.Mesh(hGeo, coneMat);
  hcR.position.set(0.68, 0.56, -8.8);
  headlightCones.add(hcL, hcR);
  headlightCones.visible = false;
  playerGroup.add(headlightCones);

  // Subtle temporary impact/shield flash ring
  shieldDome = new THREE.Mesh(
    new THREE.SphereGeometry(2.7, 18, 12),
    new THREE.MeshBasicMaterial({
      color: 0x38bdf8,
      transparent: true,
      opacity: 0.0,
      wireframe: true,
    }),
  );
  shieldDome.position.y = 0.85;
  playerGroup.add(shieldDome);
}
buildPlayerAttachments();

async function loadPlayerCar(modelPath, paintHex) {
  const url = modelPath.startsWith('http') ? modelPath : '/' + modelPath.replace(/^\/+/, '');
  return new Promise((resolve, reject) => {
    gltfLoader.load(
      url,
      (gltf) => {
        if (playerModelRoot) {
          playerGroup.remove(playerModelRoot);
        }
        playerModelRoot = gltf.scene;
        playerWheels = setupSpinWheels(playerModelRoot);
        playerBrakeMats = collectBrakeMaterials(playerModelRoot);
        setBrakeLights(playerBrakeMats, STATE.theme === 'night' ? 2.2 : 1.0);
        if (paintHex) {
          applyCarPaint(playerModelRoot, paintHex);
        }
        playerGroup.add(playerModelRoot);
        if (headlightCones) {
          headlightCones.visible = STATE.theme === 'night';
        }
        resolve();
      },
      undefined,
      reject,
    );
  });
}

// ---------------------------------------------------------------------------
// Pooled 3D Iraqi NPC Traffic Cars (Zero Per-Frame Geometry Instantiation!)
// ---------------------------------------------------------------------------
const NPC_PATHS = [
  'assets/models/cars/npc_elantra_taxi.glb',
  'assets/models/cars/npc_saipa.glb',
  'assets/models/cars/npc_peugeot_405.glb',
  'assets/models/cars/npc_sportage.glb',
];
const npcPool = []; // { root, wheels, brakeMats, active, lane, z, speedFactor, passedAwarded }
let npcSpawnCooldown = 1.6;

async function preloadNpcPool() {
  if (npcPool.length > 0) return;
  for (const p of NPC_PATHS) {
    try {
      const url = '/' + p;
      const gltf = await new Promise((res, rej) => gltfLoader.load(url, res, undefined, rej));
      const wrapper = new THREE.Group();
      wrapper.add(buildGroundContactShadow(2.2, 4.75));
      wrapper.add(gltf.scene);
      const wheels = setupSpinWheels(gltf.scene);
      const brakeMats = collectBrakeMaterials(gltf.scene);
      setBrakeLights(brakeMats, STATE.theme === 'night' ? 2.4 : 1.0);
      wrapper.visible = false;
      scene.add(wrapper);
      npcPool.push({
        root: wrapper,
        wheels,
        brakeMats,
        active: false,
        lane: 0,
        z: -120,
        speedFactor: 0.42 + Math.random() * 0.16,
        passedAwarded: false,
      });
    } catch (_) {}
  }
}

function trySpawnPooledNpc() {
  const inactive = npcPool.filter((n) => !n.active);
  if (inactive.length === 0) return;
  const activeCount = npcPool.length - inactive.length;
  if (activeCount >= 2) return;

  // Pick a lane that NEVER blocks the active gantry's correct lane when approaching!
  const blockedLanes = new Set();
  if (activeGantry && activeGantry.z > -135) {
    blockedLanes.add(activeGantry.correctLane);
  }
  for (const n of npcPool) {
    if (n.active && n.z < -65) blockedLanes.add(n.lane);
  }

  const freeLanes = [];
  for (let l = 0; l < STATE.laneCount; l++) {
    if (!blockedLanes.has(l)) freeLanes.push(l);
  }
  if (freeLanes.length === 0) return;

  const lane = freeLanes[Math.floor(Math.random() * freeLanes.length)];
  const npc = inactive[Math.floor(Math.random() * inactive.length)];
  npc.active = true;
  npc.lane = lane;
  npc.z = -125 - Math.random() * 30;
  npc.passedAwarded = false;
  npc.root.position.set(laneCenterX(lane), 0, npc.z);
  npc.root.visible = true;
  setBrakeLights(npc.brakeMats, STATE.theme === 'night' ? 2.6 : 1.1);
}

// ---------------------------------------------------------------------------
// 3D Overhead Steel Highway Gantries (Mode A Word Signs + Mode C Radar Signal)
// ---------------------------------------------------------------------------
let activeGantry = null; // { group, z, correctLane, options, signMeshes, arrowMesh, crossed }
let radarGantry = null;  // { group, z, redBulb, yellowBulb, greenBulb, signMesh, action }

function renderSignCanvasTexture(label, emoji, isEarlyKids, stateMode = 'normal') {
  const c = document.createElement('canvas');
  c.width = 512;
  c.height = 256;
  const ctx = c.getContext('2d');

  // Highway green / emerald success / coral error signboard background
  let bgTop = '#047857';
  let bgBot = '#065f46';
  let border = '#f8fafc';
  if (stateMode === 'correct') {
    bgTop = '#16a34a';
    bgBot = '#15803d';
    border = '#fef08a';
  } else if (stateMode === 'wrong') {
    bgTop = '#dc2626';
    bgBot = '#991b1b';
    border = '#fecaca';
  }

  const grad = ctx.createLinearGradient(0, 0, 0, 256);
  grad.addColorStop(0, bgTop);
  grad.addColorStop(1, bgBot);
  ctx.fillStyle = grad;
  ctx.beginPath();
  ctx.roundRect(10, 10, 492, 236, 26);
  ctx.fill();

  ctx.lineWidth = stateMode === 'correct' ? 14 : 10;
  ctx.strokeStyle = border;
  ctx.stroke();

  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';

  if (isEarlyKids) {
    // ZERO Arabic text in early_kids: oversized high-contrast picture/emoji panel!
    ctx.font = '134px "Segoe UI Emoji", "Noto Color Emoji", sans-serif';
    ctx.fillText(emoji || '⭐', 256, 134);
  } else {
    // Bold RTL Arabic signboard text (+ optional status badge)
    ctx.fillStyle = '#ffffff';
    const text = String(label || '');
    const fontSize = text.length > 14 ? 46 : (text.length > 9 ? 58 : 70);
    ctx.font = `900 ${fontSize}px system-ui, "Segoe UI", Tahoma, sans-serif`;
    ctx.direction = 'rtl';
    ctx.fillText(text, 256, stateMode === 'normal' ? 132 : 112, 448);

    if (stateMode === 'correct') {
      ctx.font = '800 42px system-ui, sans-serif';
      ctx.fillStyle = '#fef08a';
      ctx.fillText('✅ الإجابة الصحيحة', 256, 198);
    } else if (stateMode === 'wrong') {
      ctx.font = '800 42px system-ui, sans-serif';
      ctx.fillStyle = '#fecaca';
      ctx.fillText('❌ خطأ', 256, 198);
    }
  }

  if (isEarlyKids && stateMode !== 'normal') {
    ctx.font = '900 62px sans-serif';
    ctx.fillText(stateMode === 'correct' ? '✅' : '❌', 438, 66);
  }

  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

function clearWordGantry() {
  if (activeGantry) {
    scene.remove(activeGantry.group);
    activeGantry = null;
  }
}

function buildSteelArch(spanWidth) {
  const g = new THREE.Group();
  const steelMat = new THREE.MeshStandardMaterial({
    color: 0x64748b,
    metalness: 0.72,
    roughness: 0.30,
  });
  const halfSpan = spanWidth * 0.5 + 0.85;
  for (const side of [-1, 1]) {
    const pillar = new THREE.Mesh(new THREE.BoxGeometry(0.42, 6.2, 0.42), steelMat);
    pillar.position.set(side * halfSpan, 3.1, 0);
    g.add(pillar);
  }
  const beam = new THREE.Mesh(new THREE.BoxGeometry(halfSpan * 2 + 0.5, 0.46, 0.52), steelMat);
  beam.position.set(0, 6.0, 0);
  g.add(beam);
  return g;
}

window.spawnWordGantry = function (payloadJson) {
  const payload = typeof payloadJson === 'string' ? JSON.parse(payloadJson) : payloadJson;
  clearWordGantry();

  const options = payload.options || [];
  const correctLane = Number(payload.correctLane ?? 0);
  const isEarlyKids = STATE.ageMode === 'early_kids';
  const spanWidth = STATE.laneCount * STATE.laneWidth + 1.2;

  const group = buildSteelArch(spanWidth);
  const signMeshes = [];
  const signW = isEarlyKids ? 3.05 : 2.95;
  const signH = 1.65;

  for (let i = 0; i < Math.min(options.length, STATE.laneCount); i++) {
    const opt = options[i];
    const tex = renderSignCanvasTexture(opt.labelAr, opt.emoji, isEarlyKids, 'normal');
    const mat = new THREE.MeshBasicMaterial({ map: tex });
    const panel = new THREE.Mesh(new THREE.PlaneGeometry(signW, signH), mat);
    panel.position.set(laneCenterX(i), 4.75, 0.30);
    group.add(panel);

    // Metallic backplate
    const back = new THREE.Mesh(
      new THREE.BoxGeometry(signW + 0.14, signH + 0.14, 0.14),
      new THREE.MeshStandardMaterial({ color: 0x1e293b, roughness: 0.5 }),
    );
    back.position.set(laneCenterX(i), 4.75, 0.20);
    group.add(back);
    signMeshes.push({ panel, opt });
  }

  // Animated green downward arrow (hidden until wrong-answer study pause!)
  const arrowGeo = new THREE.ConeGeometry(0.55, 1.25, 4);
  arrowGeo.rotateX(Math.PI);
  const arrowMesh = new THREE.Mesh(
    arrowGeo,
    new THREE.MeshBasicMaterial({ color: 0x4ade80 }),
  );
  arrowMesh.position.set(laneCenterX(correctLane), 3.1, 0.45);
  arrowMesh.visible = false;
  group.add(arrowMesh);

  group.position.set(0, 0, -108);
  scene.add(group);

  activeGantry = {
    group,
    z: -108,
    correctLane,
    options,
    signMeshes,
    arrowMesh,
    crossed: false,
  };
};

// Mode C: 3D Traffic Signal Gantry
function clearRadarGantry() {
  if (radarGantry) {
    scene.remove(radarGantry.group);
    radarGantry = null;
  }
}

function renderRadarSignTex(action) {
  const c = document.createElement('canvas');
  c.width = 512;
  c.height = 200;
  const ctx = c.getContext('2d');
  ctx.fillStyle = '#0f172a';
  ctx.beginPath();
  ctx.roundRect(8, 8, 496, 184, 24);
  ctx.fill();
  ctx.lineWidth = 8;
  ctx.strokeStyle = '#38bdf8';
  ctx.stroke();

  const map = {
    left: '⬅️ LEFT',
    right: 'RIGHT ➡️',
    straight: '⬆️ STRAIGHT',
    stop: '🛑 STOP!',
    slow: '🐢 SLOW',
    go: '🟢 GO!',
    turbo: '🔥 TURBO!',
  };
  ctx.fillStyle = '#f8fafc';
  ctx.font = '900 68px system-ui, sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(map[action] || '⬆️ GO', 256, 102);

  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

window.setRadarCommand = function (action) {
  STATE.studyPaused = false;
  STATE.radarAction = action || 'straight';
  STATE.radarTargetLane = 1;
  STATE.targetX = laneCenterX(1);
  STATE.radarSpeedFactor = action === 'stop' ? 0.72 : 1.0;
  STATE.isBraking = false;

  clearRadarGantry();
  const spanWidth = STATE.laneCount * STATE.laneWidth + 1.2;
  const group = buildSteelArch(spanWidth);

  // Overhead Traffic Signal Housing with 3 glowing bulbs
  const housing = new THREE.Mesh(
    new THREE.BoxGeometry(3.8, 1.35, 0.55),
    new THREE.MeshStandardMaterial({ color: 0x0f172a, roughness: 0.4 }),
  );
  housing.position.set(0, 4.9, 0.25);
  group.add(housing);

  const isRed = action === 'stop';
  const isYellow = action === 'slow';
  const isGreen = action === 'go' || action === 'turbo' || action === 'straight';

  const makeBulb = (x, hex, lit) => {
    const m = new THREE.Mesh(
      new THREE.SphereGeometry(0.38, 16, 12),
      new THREE.MeshBasicMaterial({ color: lit ? hex : 0x263142 }),
    );
    m.position.set(x, 4.9, 0.55);
    group.add(m);
    return m;
  };

  const redBulb = makeBulb(-1.15, 0xef4444, isRed);
  const yellowBulb = makeBulb(0, 0xfacc15, isYellow);
  const greenBulb = makeBulb(1.15, 0x22c55e, isGreen);

  const signMesh = new THREE.Mesh(
    new THREE.PlaneGeometry(3.8, 1.45),
    new THREE.MeshBasicMaterial({ map: renderRadarSignTex(action) }),
  );
  signMesh.position.set(0, 3.25, 0.35);
  group.add(signMesh);

  group.position.set(0, 0, -96);
  scene.add(group);
  radarGantry = { group, z: -96, redBulb, yellowBulb, greenBulb, signMesh, action };
};

window.triggerRadarReaction = function (action) {
  switch (action) {
    case 'left':
      STATE.currentLane = 0;
      STATE.targetX = laneCenterX(0);
      STATE.rollAngle = -0.18;
      STATE.radarSpeedFactor = 1.1;
      break;
    case 'right':
      STATE.currentLane = STATE.laneCount - 1;
      STATE.targetX = laneCenterX(STATE.currentLane);
      STATE.rollAngle = 0.18;
      STATE.radarSpeedFactor = 1.1;
      break;
    case 'straight':
      STATE.currentLane = 1;
      STATE.targetX = laneCenterX(1);
      STATE.radarSpeedFactor = 1.15;
      break;
    case 'stop':
      STATE.radarSpeedFactor = 0.0;
      STATE.isBraking = true;
      break;
    case 'slow':
      STATE.radarSpeedFactor = 0.42;
      STATE.isBraking = true;
      break;
    case 'go':
      STATE.radarSpeedFactor = 1.35;
      STATE.isBraking = false;
      break;
    case 'turbo':
      STATE.radarSpeedFactor = 1.55;
      STATE.isBraking = false;
      STATE.turboTimer = 2.0;
      break;
  }
};

// ---------------------------------------------------------------------------
// Flutter → 3D Engine Controls & 2.2s Wrong-Answer Study Pause
// ---------------------------------------------------------------------------
window.initDriving3D = async function (configJson) {
  const cfg = typeof configJson === 'string' ? JSON.parse(configJson) : configJson;
  STATE.theme = cfg.theme || 'desert';
  STATE.ageMode = cfg.ageMode || 'standard';
  STATE.gameMode = cfg.gameMode || 'highway';
  STATE.laneCount = STATE.ageMode === 'early_kids' && STATE.gameMode === 'highway' ? 2 : 3;
  STATE.laneWidth = STATE.laneCount === 2 ? 4.25 : 3.35;
  STATE.currentLane = STATE.laneCount === 2 ? 0 : 1;
  STATE.playerX = laneCenterX(STATE.currentLane);
  STATE.targetX = STATE.playerX;
  playerGroup.position.set(STATE.playerX, 0, 0);
  STATE.baseSpeed = STATE.ageMode === 'early_kids' ? 23.0 : 30.0;
  STATE.speedMultiplier = 1.0;
  STATE.studyPaused = false;
  STATE.isBraking = false;
  STATE.turboTimer = 0;

  loadingOverlay.classList.remove('hidden');
  loadingText.textContent = 'جاري تجهيز سيارتك العراقية 3D...';

  buildEnvironment(STATE.theme, STATE.laneCount);

  try {
    await loadPlayerCar(cfg.carModelPath, cfg.paintHex);
    await preloadNpcPool();
    STATE.initialized = true;
    loadingOverlay.classList.add('hidden');
    postBridge({ type: 'loaded', laneCount: STATE.laneCount });
  } catch (err) {
    loadingText.textContent = 'تعذر تحميل المشهد ثلاثي الأبعاد';
    postBridge({ type: 'error', message: String(err?.message || err) });
  }
};

window.steerLeft = function () {
  if (STATE.studyPaused) return;
  if (STATE.currentLane > 0) window.selectLane(STATE.currentLane - 1);
};

window.steerRight = function () {
  if (STATE.studyPaused) return;
  if (STATE.currentLane < STATE.laneCount - 1) window.selectLane(STATE.currentLane + 1);
};

window.selectLane = function (laneIdx) {
  if (STATE.studyPaused) return;
  const clamped = Math.max(0, Math.min(STATE.laneCount - 1, Number(laneIdx)));
  if (clamped === STATE.currentLane) return;
  const dir = clamped > STATE.currentLane ? 1 : -1;
  STATE.currentLane = clamped;
  STATE.targetX = laneCenterX(clamped);
  STATE.rollAngle = dir * 0.16;
  STATE.yawSteer = -dir * 0.11;
};

window.setBraking = function (braking) {
  STATE.isBraking = Boolean(braking);
};

window.activateTurbo = function () {
  if (STATE.studyPaused) return;
  STATE.turboTimer = 2.8;
};

window.setSpeedMultiplier = function (mul) {
  STATE.speedMultiplier = Math.max(0.75, Math.min(1.65, Number(mul) || 1.0));
};

window.pauseForStudy = function (correctLaneIndex, wrongLaneIndex, durationMs = 2200) {
  STATE.studyPaused = true;
  STATE.studyTimer = (Number(durationMs) || 2200) / 1000;
  STATE.isBraking = true;
  STATE.turboTimer = 0;

  if (activeGantry) {
    // Pull gantry right in front of the chase camera so the child reads the green answer effortlessly
    activeGantry.z = -11.8;
    activeGantry.group.position.z = activeGantry.z;
    const isEarlyKids = STATE.ageMode === 'early_kids';
    activeGantry.signMeshes.forEach(({ panel, opt }, idx) => {
      if (idx === correctLaneIndex) {
        panel.material.map = renderSignCanvasTexture(opt.labelAr, opt.emoji, isEarlyKids, 'correct');
        panel.material.needsUpdate = true;
        panel.scale.set(1.16, 1.16, 1);
      } else if (idx === wrongLaneIndex) {
        panel.material.map = renderSignCanvasTexture(opt.labelAr, opt.emoji, isEarlyKids, 'wrong');
        panel.material.needsUpdate = true;
      }
    });
    activeGantry.arrowMesh.position.x = laneCenterX(correctLaneIndex);
    activeGantry.arrowMesh.visible = true;
  }
};

window.resumeAfterStudy = function () {
  STATE.studyPaused = false;
  STATE.studyTimer = 0;
  STATE.isBraking = false;
  clearWordGantry();
};

let shieldFlashTimer = 0;
window.triggerSuccessFx = function () {
  shieldDome.material.color.setHex(0x4ade80);
  shieldFlashTimer = 0.45;
  STATE.turboTimer = Math.max(STATE.turboTimer, 0.75);
};

window.triggerCrashFx = function (shielded) {
  shieldDome.material.color.setHex(shielded ? 0x38bdf8 : 0xf43f5e);
  shieldFlashTimer = 0.55;
};

// ---------------------------------------------------------------------------
// Direct Touch Swipe & Lane Tap Controls inside WebView
// ---------------------------------------------------------------------------
let touchStartX = null;
let touchStartY = null;
canvas.addEventListener('pointerdown', (e) => {
  touchStartX = e.clientX;
  touchStartY = e.clientY;
});
canvas.addEventListener('pointerup', (e) => {
  if (STATE.studyPaused || STATE.gameMode !== 'highway' || touchStartX === null) return;
  const dx = e.clientX - touchStartX;
  const dy = e.clientY - touchStartY;
  if (Math.abs(dx) > 34 && Math.abs(dx) > Math.abs(dy)) {
    if (dx > 0) window.steerRight();
    else window.steerLeft();
  } else if (Math.abs(dx) < 20 && Math.abs(dy) < 20) {
    const lane = Math.min(
      STATE.laneCount - 1,
      Math.max(0, Math.floor((e.clientX / window.innerWidth) * STATE.laneCount)),
    );
    window.selectLane(lane);
  }
  touchStartX = null;
  touchStartY = null;
});

// ---------------------------------------------------------------------------
// Main 60 FPS Render Loop
// ---------------------------------------------------------------------------
function resize() {
  const w = Math.max(1, window.innerWidth);
  const h = Math.max(1, window.innerHeight);
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
window.addEventListener('resize', resize);
resize();

const clock = new THREE.Clock();

function animate() {
  requestAnimationFrame(animate);
  const dt = Math.min(clock.getDelta(), 0.05);
  const elapsed = clock.elapsedTime;

  if (shieldFlashTimer > 0) {
    shieldFlashTimer = Math.max(0, shieldFlashTimer - dt);
    shieldDome.material.opacity = (shieldFlashTimer / 0.55) * 0.42;
  } else {
    shieldDome.material.opacity = 0;
  }

  if (STATE.initialized && STATE.studyPaused) {
    // Freeze highway & animate glowing downward green arrow on correct signboard
    setBrakeLights(playerBrakeMats, 6.0);
    if (activeGantry && activeGantry.arrowMesh.visible) {
      activeGantry.arrowMesh.position.y = 3.05 + Math.sin(elapsed * 9) * 0.28;
    }
    renderer.render(scene, camera);
    return;
  }

  if (STATE.initialized) {
    if (STATE.turboTimer > 0) {
      STATE.turboTimer = Math.max(0, STATE.turboTimer - dt);
    }
    const isTurbo = STATE.turboTimer > 0;
    const brakeMul = STATE.isBraking ? 0.36 : 1.0;
    const turboMul = isTurbo ? 1.55 : 1.0;
    const modeMul = STATE.gameMode === 'radar' ? STATE.radarSpeedFactor : STATE.speedMultiplier;
    const targetSpeed = STATE.baseSpeed * modeMul * brakeMul * turboMul;
    STATE.currentSpeed += (targetSpeed - STATE.currentSpeed) * Math.min(1, dt * 6.5);

    const dist = STATE.currentSpeed * dt;

    // 1. Scroll asphalt texture & roadside 3D scenery
    if (roadTexture) {
      roadTexture.offset.y += dist * 0.10;
    }
    if (riverMesh) {
      riverMesh.position.y = -3.4 + Math.sin(elapsed * 2.2) * 0.08;
    }
    for (const item of sceneryItems) {
      item.obj.position.z += dist;
      if (item.obj.position.z > 16) {
        item.obj.position.z -= item.loopLen;
      }
    }

    // 2. Smooth lateral lane switch with realistic 3D chassis roll & yaw steer
    STATE.playerX += (STATE.targetX - STATE.playerX) * Math.min(1, dt * 11.5);
    STATE.rollAngle *= Math.pow(0.03, dt);
    STATE.yawSteer *= Math.pow(0.02, dt);
    playerGroup.position.x = STATE.playerX;
    playerGroup.rotation.z = STATE.rollAngle;
    playerGroup.rotation.y = STATE.yawSteer;

    // Spin all 4 player wheels smoothly synced to real speed
    const wheelAngVel = STATE.currentSpeed / 0.34;
    for (const w of playerWheels) {
      w.rotation.x -= wheelAngVel * dt;
    }

    // Brake light flare & Nitro exhaust flames + dynamic FOV widening
    const baseTail = STATE.theme === 'night' ? 2.2 : 1.0;
    setBrakeLights(playerBrakeMats, STATE.isBraking ? 6.2 : baseTail);

    const targetFov = isTurbo ? 62 : 54;
    camera.fov += (targetFov - camera.fov) * Math.min(1, dt * 5.0);
    camera.position.x += (STATE.playerX * 0.42 - camera.position.x) * Math.min(1, dt * 5.5);
    camera.lookAt(STATE.playerX * 0.30, 1.35, -20);
    camera.updateProjectionMatrix();

    if (isTurbo) {
      const flicker = 0.72 + Math.sin(elapsed * 42) * 0.25;
      nitroFlameL.material.opacity = flicker;
      nitroFlameR.material.opacity = flicker;
      nitroFlameL.scale.set(1, 1, 0.9 + Math.sin(elapsed * 50) * 0.35);
      nitroFlameR.scale.set(1, 1, 0.9 + Math.cos(elapsed * 50) * 0.35);
      if (speedLineMat) speedLineMat.opacity = 0.38;
      if (speedLinesGroup) {
        for (const s of speedLinesGroup.children) {
          s.position.z += dist * 1.4;
          if (s.position.z > 8) s.position.z -= 20;
        }
      }
    } else {
      nitroFlameL.material.opacity = 0;
      nitroFlameR.material.opacity = 0;
      if (speedLineMat) speedLineMat.opacity = 0;
    }

    // 3. Advance pooled 3D Iraqi NPC traffic cars (Mode A)
    if (STATE.gameMode === 'highway') {
      npcSpawnCooldown -= dt;
      if (npcSpawnCooldown <= 0) {
        trySpawnPooledNpc();
        npcSpawnCooldown = 1.8 + Math.random() * 1.6;
      }
      for (const npc of npcPool) {
        if (!npc.active) continue;
        const relSpeed = Math.max(4, STATE.currentSpeed * (1.0 - npc.speedFactor));
        npc.z += relSpeed * dt;
        npc.root.position.z = npc.z;
        for (const w of npc.wheels) {
          w.rotation.x -= (STATE.currentSpeed * npc.speedFactor / 0.33) * dt;
        }
        // Award near-miss bonus when cleanly overtaking an NPC in an adjacent lane
        if (!npc.passedAwarded && npc.z > 3.2 && npc.lane !== STATE.currentLane) {
          npc.passedAwarded = true;
          if (Math.abs(npc.lane - STATE.currentLane) === 1 && STATE.currentSpeed > 24) {
            postBridge({ type: 'nearMiss', lane: npc.lane });
          }
        }
        if (npc.z > 14) {
          npc.active = false;
          npc.root.visible = false;
        }
      }
    }

    // 4. Advance overhead 3D Word Gantry (Mode A)
    if (STATE.gameMode === 'highway' && activeGantry && !activeGantry.crossed) {
      activeGantry.z += dist * 0.92;
      activeGantry.group.position.z = activeGantry.z;
      if (activeGantry.z >= -1.2) {
        activeGantry.crossed = true;
        const chosen = STATE.currentLane;
        const isCorrect = chosen === activeGantry.correctLane;
        postBridge({
          type: 'gateCrossed',
          chosenLane: chosen,
          correctLane: activeGantry.correctLane,
          isCorrect,
        });
      }
    }

    // 5. Advance overhead 3D Traffic Signal Gantry (Mode C Radar)
    if (STATE.gameMode === 'radar' && radarGantry) {
      radarGantry.z = Math.min(-14, radarGantry.z + dist * 0.62);
      radarGantry.group.position.z = radarGantry.z;
    }

    // 6. Throttled live KM/H telemetry to Flutter HUD
    STATE.lastSpeedReport += dt;
    if (STATE.lastSpeedReport >= 0.14) {
      STATE.lastSpeedReport = 0;
      const kmh = Math.round(STATE.currentSpeed * 3.1);
      if (kmh !== STATE.lastReportedKmh) {
        STATE.lastReportedKmh = kmh;
        postBridge({ type: 'speed', kmh });
      }
    }
  }

  renderer.render(scene, camera);
}

animate();

// Signal Flutter immediately that WebView JS is ready to receive initDriving3D(...)
if (!STATE.readySent) {
  STATE.readySent = true;
  postBridge({ type: 'ready' });
}
