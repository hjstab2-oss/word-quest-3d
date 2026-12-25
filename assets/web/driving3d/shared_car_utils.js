import * as THREE from './vendor/three.module.min.js';
import { GLTFLoader } from './vendor/GLTFLoader.js';
import { DRACOLoader } from './vendor/DRACOLoader.js';

const SKIP_PAINT_MAT_RE =
  /(glass|window|windshield|tire|tyre|rubber|sidewall|brake_lights|headlight|taillight|light|lamp|chrome|chrom|mirror|taxi_beacon|interior|leather|carpet|plate|shadow)/i;

/**
 * Creates a 100% offline GLTFLoader + DRACOLoader backed by local ./vendor/ WASM files.
 */
export function createDracoGltfLoader() {
  const dracoLoader = new DRACOLoader();
  dracoLoader.setDecoderPath('./vendor/');
  dracoLoader.setDecoderConfig({ type: 'wasm' });
  const gltfLoader = new GLTFLoader();
  gltfLoader.setDRACOLoader(dracoLoader);
  return { gltfLoader, dracoLoader };
}

/**
 * Smart Live Car Paint Helper:
 *   1. Primarily updates every material named `car_body_paint`.
 *   2. Fallback guard: if a model lacks `car_body_paint`, safely recolors the largest
 *      exterior opaque non-glass, non-tire, non-chrome, non-emissive body material.
 */
export function applyCarPaint(carRoot, hex) {
  if (!carRoot || !hex) return 0;

  const targetColor = new THREE.Color(hex);
  const directMats = new Set();

  carRoot.traverse((obj) => {
    if (!obj.isMesh || !obj.material) return;
    const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
    for (const m of mats) {
      if (m && m.name === 'car_body_paint') {
        directMats.add(m);
      }
    }
  });

  if (directMats.size > 0) {
    for (const m of directMats) {
      if (m.color) m.color.copy(targetColor);
      if ('metalness' in m) m.metalness = 0.30;
      if ('roughness' in m) m.roughness = 0.22;
      if ('clearcoat' in m) {
        m.clearcoat = 0.85;
        m.clearcoatRoughness = 0.08;
      }
      m.needsUpdate = true;
    }
    return directMats.size;
  }

  // Fallback guard: pick largest exterior opaque non-glass/non-tire/non-chrome/non-emissive material
  let bestMat = null;
  let bestScore = -1;
  const matScores = new Map();

  carRoot.traverse((obj) => {
    if (!obj.isMesh || !obj.material || !obj.geometry) return;
    if (obj.name && obj.name.startsWith('wheel_')) return;
    const pos = obj.geometry.getAttribute('position');
    const vCount = pos ? pos.count : 0;
    const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
    for (const m of mats) {
      if (!m) continue;
      if (SKIP_PAINT_MAT_RE.test(m.name || '')) continue;
      if (m.transparent && m.opacity < 0.85) continue;
      if (m.emissiveIntensity && m.emissiveIntensity > 0.6) continue;
      if ((m.metalness ?? 0) > 0.85 && (m.roughness ?? 1) < 0.2) continue;
      const next = (matScores.get(m) || 0) + vCount;
      matScores.set(m, next);
      if (next > bestScore) {
        bestScore = next;
        bestMat = m;
      }
    }
  });

  if (bestMat && bestMat.color) {
    bestMat.color.copy(targetColor);
    if ('metalness' in bestMat) bestMat.metalness = 0.30;
    if ('roughness' in bestMat) bestMat.roughness = 0.22;
    bestMat.needsUpdate = true;
    return 1;
  }
  return 0;
}

/**
 * Anti-Wobble Wheel Pivot Guard:
 * Collects wheel_fl, wheel_fr, wheel_rl, wheel_rr. If any wheel's local Box3 center
 * deviates from (0,0,0) by > 0.01, wraps it in a centered THREE.Group pivot so
 * wheel.rotation.x always spins cleanly around its axle without wobble.
 */
export function setupSpinWheels(carRoot) {
  const rawWheels = [];
  carRoot.traverse((obj) => {
    if (obj.name && /^wheel_(fl|fr|rl|rr)$/i.test(obj.name)) {
      rawWheels.push(obj);
    }
  });

  const pivots = [];
  for (const wheelObj of rawWheels) {
    wheelObj.updateMatrixWorld(true);
    const localBox = new THREE.Box3();
    wheelObj.traverse((child) => {
      if (child.isMesh && child.geometry) {
        child.geometry.computeBoundingBox();
        if (child.geometry.boundingBox) {
          localBox.union(child.geometry.boundingBox);
        }
      }
    });

    const localCenter = new THREE.Vector3();
    if (!localBox.isEmpty()) {
      localBox.getCenter(localCenter);
    }

    let pivot = wheelObj;
    if (localCenter.length() > 0.01 && wheelObj.parent) {
      const parent = wheelObj.parent;
      const group = new THREE.Group();
      group.name = `${wheelObj.name}_pivot`;
      group.position.copy(wheelObj.position).add(localCenter);
      wheelObj.position.copy(localCenter).negate();
      parent.add(group);
      group.add(wheelObj);
      pivot = group;
    }
    pivots.push(pivot);
  }
  return pivots;
}

/**
 * Collects all `brake_lights` materials inside carRoot.
 */
export function collectBrakeMaterials(carRoot) {
  const found = new Set();
  carRoot.traverse((obj) => {
    if (!obj.isMesh || !obj.material) return;
    const mats = Array.isArray(obj.material) ? obj.material : [obj.material];
    for (const m of mats) {
      if (m && m.name === 'brake_lights') {
        if (m.emissive) m.emissive.setHex(0xff1818);
        found.add(m);
      }
    }
  });
  return Array.from(found);
}

export function setBrakeLights(brakeMats, intensity) {
  for (const m of brakeMats) {
    if (m.emissive) m.emissive.setHex(0xff1818);
    m.emissiveIntensity = intensity;
    m.needsUpdate = true;
  }
}

/**
 * Creates a soft elliptical ground contact shadow mesh (zero shadow-map GPU overhead).
 */
export function buildGroundContactShadow(width = 2.35, length = 5.15) {
  const size = 128;
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  const ctx = c.getContext('2d');
  const grad = ctx.createRadialGradient(
    size * 0.5,
    size * 0.5,
    size * 0.08,
    size * 0.5,
    size * 0.5,
    size * 0.49,
  );
  grad.addColorStop(0.0, 'rgba(0, 0, 0, 0.72)');
  grad.addColorStop(0.55, 'rgba(0, 0, 0, 0.45)');
  grad.addColorStop(1.0, 'rgba(0, 0, 0, 0.0)');
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, size, size);

  const tex = new THREE.CanvasTexture(c);
  const mat = new THREE.MeshBasicMaterial({
    map: tex,
    transparent: true,
    depthWrite: false,
  });
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(width, length), mat);
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.y = 0.015;
  return mesh;
}
