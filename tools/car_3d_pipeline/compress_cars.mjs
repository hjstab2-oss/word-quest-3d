import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { NodeIO } from '@gltf-transform/core';
import {
  ALL_EXTENSIONS,
  EXTTextureWebP,
  KHRDracoMeshCompression,
} from '@gltf-transform/extensions';
import {
  dedup,
  draco,
  prune,
  simplify,
  weld,
} from '@gltf-transform/functions';
import draco3d from 'draco3dgltf';
import { MeshoptSimplifier } from 'meshoptimizer';
import sharp from 'sharp';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..', '..');
const intermediateDir = path.join(__dirname, 'intermediate');
const outputDir = path.join(repoRoot, 'assets', 'models', 'cars');
const catalogPath = path.join(repoRoot, 'assets', 'data', 'iraqi_cars.json');

function countTriangles(document) {
  let tris = 0;
  for (const mesh of document.getRoot().listMeshes()) {
    for (const prim of mesh.listPrimitives()) {
      const indices = prim.getIndices();
      const pos = prim.getAttribute('POSITION');
      if (indices) {
        tris += Math.floor(indices.getCount() / 3);
      } else if (pos) {
        tris += Math.floor(pos.getCount() / 3);
      }
    }
  }
  return tris;
}

function compressTextureViaPillow(rawBytes, maxDim, quality = 78) {
  const tmpIn = path.join(os.tmpdir(), `wq3d_tex_in_${process.pid}_${Math.random().toString(36).slice(2)}`);
  const tmpOut = `${tmpIn}.webp`;
  try {
    fs.writeFileSync(tmpIn, Buffer.from(rawBytes));
    const pyCode = [
      'import sys',
      'from PIL import Image',
      'im = Image.open(sys.argv[1])',
      'im = im.convert("RGBA") if ("A" in im.getbands() or im.mode in ("LA","PA","RGBA")) else im.convert("RGB")',
      'im.thumbnail((int(sys.argv[3]), int(sys.argv[3])), Image.Resampling.LANCZOS)',
      'im.save(sys.argv[2], format="WEBP", quality=int(sys.argv[4]), method=6)',
    ].join('; ');
    execFileSync('python', ['-c', pyCode, tmpIn, tmpOut, String(maxDim), String(quality)], {
      stdio: 'ignore',
    });
    return fs.readFileSync(tmpOut);
  } finally {
    if (fs.existsSync(tmpIn)) fs.unlinkSync(tmpIn);
    if (fs.existsSync(tmpOut)) fs.unlinkSync(tmpOut);
  }
}

function sanitizeBrokenTextures(doc) {
  const broken = new Set();
  for (const tex of doc.getRoot().listTextures()) {
    const bytes = tex.getImage();
    if (!bytes || bytes.byteLength === 0) {
      broken.add(tex);
    }
  }
  if (broken.size === 0) return;
  for (const mat of doc.getRoot().listMaterials()) {
    if (broken.has(mat.getBaseColorTexture())) mat.setBaseColorTexture(null);
    if (broken.has(mat.getMetallicRoughnessTexture())) mat.setMetallicRoughnessTexture(null);
    if (broken.has(mat.getNormalTexture())) mat.setNormalTexture(null);
    if (broken.has(mat.getOcclusionTexture())) mat.setOcclusionTexture(null);
    if (broken.has(mat.getEmissiveTexture())) mat.setEmissiveTexture(null);
  }
  for (const tex of broken) {
    tex.dispose();
  }
}

async function safeReadGlb(io, filePath) {
  try {
    return await io.read(filePath);
  } catch (err) {
    // Defensive guard: if a GLB contains a broken texture entry (missing source/image)
    // causing @gltf-transform ReaderContext.setTextureInfo to fail on setMagFilter,
    // patch the JSON chunk in memory by clearing invalid texture references before reading.
    const buf = fs.readFileSync(filePath);
    if (buf.length < 20 || buf.readUInt32LE(0) !== 0x46546c67) throw err;
    const jsonLen = buf.readUInt32LE(12);
    const jsonStr = buf.subarray(20, 20 + jsonLen).toString('utf8').replace(/\0+$/, '');
    const gltf = JSON.parse(jsonStr);
    const validImages = new Set((gltf.images || []).map((_, i) => i));
    const badTexIdx = new Set();
    if (Array.isArray(gltf.textures)) {
      gltf.textures.forEach((t, i) => {
        const src = t?.source ?? t?.extensions?.EXT_texture_webp?.source;
        if (src === undefined || !validImages.has(src)) badTexIdx.add(i);
      });
    }
    if (badTexIdx.size === 0) throw err;
    const stripBad = (obj) => {
      if (!obj || typeof obj !== 'object') return;
      for (const k of Object.keys(obj)) {
        const v = obj[k];
        if (v && typeof v === 'object' && typeof v.index === 'number' && k.toLowerCase().includes('texture')) {
          if (badTexIdx.has(v.index)) delete obj[k];
        } else if (v && typeof v === 'object') {
          stripBad(v);
        }
      }
    };
    stripBad(gltf.materials);
    gltf.textures = (gltf.textures || []).map((t, i) =>
      badTexIdx.has(i) ? { source: 0 } : t,
    );
    const newJsonBuf = Buffer.from(JSON.stringify(gltf), 'utf8');
    const pad = (4 - (newJsonBuf.length % 4)) % 4;
    const paddedJson = Buffer.concat([newJsonBuf, Buffer.alloc(pad, 0x20)]);
    const binChunk = buf.subarray(20 + jsonLen);
    const header = Buffer.alloc(12);
    header.writeUInt32LE(0x46546c67, 0);
    header.writeUInt32LE(2, 4);
    header.writeUInt32LE(12 + 8 + paddedJson.length + binChunk.length, 8);
    const jsonHeader = Buffer.alloc(8);
    jsonHeader.writeUInt32LE(paddedJson.length, 0);
    jsonHeader.writeUInt32LE(0x4e4f534a, 4);
    const patched = Buffer.concat([header, jsonHeader, paddedJson, binChunk]);
    console.warn(`[WARN] Patched ${badTexIdx.size} broken texture ref(s) in ${path.basename(filePath)}`);
    return await io.readBinary(new Uint8Array(patched));
  }
}

async function main() {
  fs.mkdirSync(outputDir, { recursive: true });
  await MeshoptSimplifier.ready;

  const io = new NodeIO()
    .registerExtensions(ALL_EXTENSIONS)
    .registerDependencies({
      'draco3d.decoder': await draco3d.createDecoderModule(),
      'draco3d.encoder': await draco3d.createEncoderModule(),
    });

  const manifestPath = path.join(intermediateDir, 'build_manifest.json');
  const buildManifest = fs.existsSync(manifestPath)
    ? JSON.parse(fs.readFileSync(manifestPath, 'utf8'))
    : [];
  const manifestById = new Map(buildManifest.map((m) => [m.id, m]));

  const overridesPath = path.join(__dirname, 'car_overrides.json');
  const overrides = fs.existsSync(overridesPath)
    ? JSON.parse(fs.readFileSync(overridesPath, 'utf8'))
    : {};

  const catalog = JSON.parse(fs.readFileSync(catalogPath, 'utf8'));
  const rawSketchfabDir = path.join(repoRoot, 'raw_models', 'sketchfab');
  const rawUntexturedDir = path.join(repoRoot, 'raw_models', 'untextured');

  const entries = [
    ...catalog.cars.map((c) => ({
      id: c.id,
      nameEn: c.name_en,
      nameAr: c.iraqi_nickname || c.name_ar,
      accentHex: c.accent_hex || '#3B82F6',
      isNpc: false,
      maxTris: 45000,
      texSize: 512,
      maxSizeKb: 700,
    })),
    ...catalog.npc_traffic.map((n) => ({
      id: n.id,
      nameEn: n.name_en,
      nameAr: n.name_ar,
      accentHex: n.accent_hex || '#F5B818',
      isNpc: true,
      maxTris: 20000,
      texSize: 256,
      maxSizeKb: 450,
    })),
  ];

  const auditRows = [];
  let totalBytes = 0;

  async function compressTexturesInDoc(doc, maxDim, quality) {
    const textures = doc.getRoot().listTextures();
    if (textures.length === 0) return;
    let hasWebp = false;
    for (const tex of textures) {
      const rawBytes = tex.getImage();
      if (!rawBytes || rawBytes.byteLength === 0) continue;
      const alreadySmallWebp =
        tex.getMimeType() === 'image/webp' && rawBytes.byteLength <= 12288;
      if (alreadySmallWebp) {
        hasWebp = true;
        continue;
      }
      try {
        const webpBuf = compressTextureViaPillow(rawBytes, maxDim, quality);
        if (webpBuf.byteLength < rawBytes.byteLength || tex.getMimeType() !== 'image/webp') {
          tex.setImage(new Uint8Array(webpBuf));
          tex.setMimeType('image/webp');
        }
        hasWebp = true;
      } catch (pilErr) {
        try {
          const webpBuf = await sharp(Buffer.from(rawBytes))
            .toColourspace('srgb')
            .resize(maxDim, maxDim, {
              fit: 'inside',
              withoutEnlargement: true,
            })
            .webp({ quality })
            .toBuffer();
          tex.setImage(new Uint8Array(webpBuf));
          tex.setMimeType('image/webp');
          hasWebp = true;
        } catch (texErr) {
          console.warn(
            `[WARN] Texture "${tex.getName()}" kept original (${pilErr.message} / ${texErr.message})`,
          );
        }
      }
    }
    if (hasWebp) {
      doc.createExtension(EXTTextureWebP).setRequired(false);
    }
  }

  for (const item of entries) {
    const inFile = path.join(intermediateDir, `${item.id}.glb`);
    const outFile = path.join(outputDir, `${item.id}.glb`);
    if (!fs.existsSync(inFile)) {
      console.warn(`[WARN] Missing intermediate GLB for ${item.id}: ${inFile}`);
      continue;
    }

    const doc = await safeReadGlb(io, inFile);

    // 0. Guard against any broken/empty texture references (prevents setMagFilter crashes)
    sanitizeBrokenTextures(doc);

    // Resolve true Tier accurately even after partial (-Only) runs!
    const meta = manifestById.get(item.id);
    const detectedTier =
      meta?.tier ??
      (fs.existsSync(path.join(rawSketchfabDir, `${item.id}.glb`))
        ? 'Sketchfab'
        : fs.existsSync(path.join(rawUntexturedDir, `${item.id}.glb`))
          ? 'Untextured'
          : 'Procedural');
    const isSketchfab = detectedTier === 'Sketchfab';

    // 1. Strip heavy normal/occlusion maps on non-Sketchfab tiers; keep Sketchfab albedo/PBR intact
    if (!isSketchfab) {
      for (const mat of doc.getRoot().listMaterials()) {
        mat.setNormalTexture(null);
        mat.setOcclusionTexture(null);
      }
    }

    // 2. Deduplicate & weld (strictly preserve wheel_fl/fr/rl/rr nodes & axle pivots — never join/flatten!)
    await doc.transform(dedup(), weld({ tolerance: 0.0001 }));

    // 3. Safe simplify only if exceeding triangle budget
    const preTris = countTriangles(doc);
    if (preTris > item.maxTris) {
      const ratio = Math.max(0.15, (item.maxTris * 0.94) / preTris);
      await doc.transform(
        simplify({
          simplifier: MeshoptSimplifier,
          ratio,
          error: 0.01,
        }),
      );
    }

    // 4. Resize & lossy-WebP compress textures (512px player / 256px NPC)
    await compressTexturesInDoc(doc, item.texSize, 78);

    // 5. Prune unused buffers/textures & apply Draco mesh compression
    await doc.transform(
      prune(),
      draco({
        quantizePosition: 14,
        quantizeNormal: 10,
        quantizeTexcoord: 12,
      }),
    );

    doc.createExtension(KHRDracoMeshCompression);
    await io.write(outFile, doc);

    // 6. Adaptive size-budget pass: if player car > 700 KB (e.g. Sorento / Elantra),
    //    strip redundant metallicRoughness/emissive/normal/occlusion image maps & re-compress at 384px q=72 (or 256px q=68).
    let bytes = fs.statSync(outFile).size;
    if (bytes > item.maxSizeKb * 1024) {
      for (const mat of doc.getRoot().listMaterials()) {
        mat.setMetallicRoughnessTexture(null);
        mat.setOcclusionTexture(null);
        mat.setNormalTexture(null);
        if (mat.getName() !== 'brake_lights' && mat.getName() !== 'taxi_beacon_glow') {
          mat.setEmissiveTexture(null);
        }
      }
      await doc.transform(prune());
      await compressTexturesInDoc(doc, Math.min(384, item.texSize), 72);
      await doc.transform(prune());
      await io.write(outFile, doc);
      bytes = fs.statSync(outFile).size;

      if (bytes > item.maxSizeKb * 1024) {
        await compressTexturesInDoc(doc, 256, 66);
        await doc.transform(prune());
        await io.write(outFile, doc);
        bytes = fs.statSync(outFile).size;
      }
    }

    const finalTris = countTriangles(doc);
    totalBytes += bytes;
    const kb = +(bytes / 1024).toFixed(1);

    const wheelNodes = doc
      .getRoot()
      .listNodes()
      .map((n) => n.getName())
      .filter((name) => name.startsWith('wheel_'));
    const matNames = doc
      .getRoot()
      .listMaterials()
      .map((m) => m.getName());
    const hasBrakeMat = matNames.includes('brake_lights');
    const hasBodyPaint = matNames.includes('car_body_paint');

    auditRows.push({
      id: item.id,
      name_en: item.nameEn,
      name_ar: item.nameAr,
      accent_hex: item.accentHex,
      is_npc: item.isNpc,
      tier: detectedTier,
      yaw_deg: meta?.yaw_deg ?? overrides?.[item.id]?.yaw_deg ?? 0,
      triangles: finalTris,
      size_kb: kb,
      wheels: wheelNodes.length,
      has_brake_lights: hasBrakeMat,
      has_body_paint: hasBodyPaint,
      file: `assets/models/cars/${item.id}.glb`,
    });
  }

  // Write audit metadata for previewer & verification
  const auditPath = path.join(outputDir, 'audit_stats.json');
  fs.writeFileSync(
    auditPath,
    JSON.stringify(
      {
        generated_at: new Date().toISOString(),
        total_cars: auditRows.length,
        total_mb: +(totalBytes / (1024 * 1024)).toFixed(2),
        cars: auditRows,
      },
      null,
      2,
    ),
    'utf8',
  );

  // Print clean console audit table
  console.log('\n=========================================================================================');
  console.log(' WORD QUEST 3D — 17 IRAQI CARS DRACO GLB AUDIT TABLE (Phase I-1.6)');
  console.log('=========================================================================================');
  console.log(
    `${'ID'.padEnd(20)} | ${'Tier'.padEnd(10)} | ${'Role'.padEnd(6)} | ${'Tris'.padStart(7)} | ${'Size KB'.padStart(8)} | Wheels | Brake | Paint`,
  );
  console.log('-----------------------------------------------------------------------------------------');
  for (const r of auditRows) {
    console.log(
      `${r.id.padEnd(20)} | ${r.tier.padEnd(10)} | ${(r.is_npc ? 'NPC' : 'Player').padEnd(6)} | ${String(r.triangles).padStart(7)} | ${r.size_kb.toFixed(1).padStart(8)} | ${String(r.wheels).padStart(6)} | ${(r.has_brake_lights ? 'YES' : 'NO').padEnd(5)} | ${r.has_body_paint ? 'YES' : 'NO'}`,
    );
  }
  console.log('-----------------------------------------------------------------------------------------');
  console.log(
    `TOTAL: ${auditRows.length} models | ${(totalBytes / (1024 * 1024)).toFixed(2)} MB (${(totalBytes / 1024).toFixed(1)} KB) -> assets/models/cars/`,
  );
  console.log('=========================================================================================\n');
}

main().catch((err) => {
  console.error('[COMPRESS ERROR]', err);
  process.exit(1);
});
