(function () {
  'use strict';

  function parseCssColor(hex, fallback) {
    try {
      return new THREE.Color(hex || fallback || '#5E4BCE');
    } catch (_) {
      return new THREE.Color(fallback || '#5E4BCE');
    }
  }

  function makeBookSpineTexture(spec, trackTex) {
    var canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 1024;
    var ctx = canvas.getContext('2d');
    var bg = spec.spineColor || spec.frontColor || '#5B45A8';
    var foil = spec.foilColor || '#F3D58D';
    var textCol = spec.spineDarkText ? '#241C3A' : '#FAF5EE';

    ctx.fillStyle = bg;
    ctx.fillRect(0, 0, 256, 1024);

    // Subtle cloth weave
    ctx.fillStyle = 'rgba(255,255,255,0.04)';
    for (var y = 0; y < 1024; y += 8) {
      ctx.fillRect(0, y, 256, 2);
    }

    // Gold/ink spine bands
    ctx.fillStyle = foil;
    ctx.fillRect(24, 52, 208, 12);
    ctx.fillRect(24, 72, 208, 4);
    ctx.fillRect(24, 956, 208, 12);

    // Rotated crisp sharp title & author on the vertical spine
    ctx.save();
    ctx.translate(128, 512);
    ctx.rotate(Math.PI * 0.5);
    ctx.fillStyle = textCol;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    var title = (spec.title || 'Booklynn Book').slice(0, 40);
    ctx.font = 'bold 42px Georgia, serif';
    ctx.fillText(title, 0, -14, 760);

    var author = (spec.author || '').slice(0, 32);
    if (author) {
      ctx.globalAlpha = 0.82;
      ctx.font = '26px sans-serif';
      ctx.fillText(author, 0, 34, 720);
      ctx.globalAlpha = 1.0;
    }
    ctx.restore();

    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.anisotropy = 4;
    return trackTex(tex);
  }

  function makeCoverFaceTexture(spec, isFront, trackTex) {
    var canvas = document.createElement('canvas');
    canvas.width = 512;
    canvas.height = 768;
    var ctx = canvas.getContext('2d');
    var bg = isFront ? (spec.frontColor || '#5B45A8') : (spec.backColor || spec.frontColor || '#3D2E75');
    var foil = spec.foilColor || '#F3D58D';
    var textCol = spec.spineDarkText ? '#241C3A' : '#FAF5EE';

    ctx.fillStyle = bg;
    ctx.fillRect(0, 0, 512, 768);

    // Linen grain
    ctx.strokeStyle = 'rgba(255,255,255,0.05)';
    ctx.lineWidth = 2;
    for (var i = 0; i < 768; i += 8) {
      ctx.beginPath(); ctx.moveTo(0, i); ctx.lineTo(512, i); ctx.stroke();
    }

    // Embossed frame
    ctx.strokeStyle = foil;
    ctx.lineWidth = 6;
    ctx.strokeRect(28, 32, 456, 704);
    ctx.lineWidth = 2;
    ctx.strokeRect(40, 44, 432, 680);

    if (isFront) {
      ctx.fillStyle = textCol;
      ctx.textAlign = 'center';
      ctx.font = 'bold 42px Georgia, serif';
      var words = (spec.title || 'Booklynn').split(/\s+/);
      var lines = [];
      var cur = '';
      words.forEach(function (w) {
        if ((cur + ' ' + w).trim().length > 16) {
          if (cur) lines.push(cur);
          cur = w;
        } else {
          cur = (cur + ' ' + w).trim();
        }
      });
      if (cur) lines.push(cur);
      lines.slice(0, 4).forEach(function (line, idx) {
        ctx.fillText(line, 256, 220 + idx * 54, 390);
      });

      ctx.fillStyle = foil;
      ctx.font = '26px sans-serif';
      ctx.fillText((spec.author || 'Unknown Author').slice(0, 28), 256, 560, 390);
    } else {
      ctx.fillStyle = foil;
      ctx.textAlign = 'center';
      ctx.font = 'bold 24px Georgia, serif';
      ctx.fillText('BOOKLYNN EDITION', 256, 360);
      ctx.fillStyle = textCol;
      ctx.globalAlpha = 0.72;
      ctx.font = '20px sans-serif';
      var pagesLabel = spec.pages ? (spec.pages + ' pages') : 'Personal Sanctuary';
      ctx.fillText(pagesLabel, 256, 410);
      ctx.globalAlpha = 1.0;
    }

    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.anisotropy = 4;
    return trackTex(tex);
  }

  function makeEdgeTexture(trackTex) {
    var canvas = document.createElement('canvas');
    canvas.width = 128;
    canvas.height = 256;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = '#F5ECD8';
    ctx.fillRect(0, 0, 128, 256);
    for (var y = 0; y < 256; y += 3) {
      ctx.fillStyle = y % 6 === 0 ? 'rgba(120,100,72,0.14)' : 'rgba(255,255,255,0.22)';
      ctx.fillRect(0, y, 128, 1);
    }
    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return trackTex(tex);
  }

  function buildShelfBookVolume(spec, helpers) {
    var w = spec.width || 0.155;
    var h = spec.height || 0.235;
    var d = spec.thickness || 0.036;

    var spineMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      map: makeBookSpineTexture(spec, helpers.trackTex),
      roughness: 0.68,
      metalness: 0.08
    }));
    var frontMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      map: makeCoverFaceTexture(spec, true, helpers.trackTex),
      roughness: 0.62,
      metalness: 0.08
    }));
    var backMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      map: makeCoverFaceTexture(spec, false, helpers.trackTex),
      roughness: 0.72,
      metalness: 0.06
    }));
    var edgeMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      map: makeEdgeTexture(helpers.trackTex),
      roughness: 0.88,
      metalness: 0.0
    }));

    // Optional async cover artwork enhancement when reachable & CORS-enabled
    if (spec.coverImageUrl && (spec.coverImageUrl.indexOf('http') === 0 || spec.coverImageUrl.indexOf('data:') === 0)) {
      try {
        var loader = new THREE.TextureLoader();
        loader.setCrossOrigin('anonymous');
        loader.load(
          spec.coverImageUrl,
          function (tex) {
            tex.colorSpace = THREE.SRGBColorSpace;
            helpers.trackTex(tex);
            frontMat.map = tex;
            frontMat.needsUpdate = true;
          },
          undefined,
          function () {}
        );
      } catch (_) {}
    }

    // BoxGeometry faces: [+X fore-edge, -X spine, +Y top, -Y bottom, +Z front cover, -Z back cover]
    var geo = helpers.trackGeo(new THREE.BoxGeometry(w, h, d));
    var mesh = new THREE.Mesh(geo, [edgeMat, spineMat, edgeMat, edgeMat, frontMat, backMat]);
    mesh.castShadow = true;
    mesh.receiveShadow = true;

    // Optional accurate physical bookmark ribbon proportional to reading progress
    if (spec.hasBookmark) {
      var ribbonMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: '#E5A93B',
        roughness: 0.5,
        metalness: 0.15
      }));
      var ribbon = new THREE.Mesh(
        helpers.trackGeo(new THREE.BoxGeometry(0.016, h + 0.036, 0.004)),
        ribbonMat
      );
      var frac = Math.max(0.05, Math.min(0.95, spec.bookmarkFraction || 0.25));
      ribbon.position.set(-w * 0.35 + frac * (w * 0.7), -0.012, d * 0.5 + 0.002);
      mesh.add(ribbon);
    }

    return mesh;
  }

  function createWoodOrPaintMaterial(materialCfg, helpers) {
    var baseHex = materialCfg && materialCfg.baseColor ? materialCfg.baseColor : '#C2956B';
    var trimHex = materialCfg && materialCfg.trimColor ? materialCfg.trimColor : '#9C724E';
    var useGrain = !materialCfg || materialCfg.woodGrain !== false;
    var rough = materialCfg && typeof materialCfg.roughness === 'number' ? materialCfg.roughness : 0.7;

    if (useGrain) {
      var tex = helpers.makeWoodTexture(baseHex, trimHex);
      return helpers.trackMat(new THREE.MeshStandardMaterial({
        map: tex,
        roughness: rough,
        metalness: 0.04
      }));
    }
    return helpers.trackMat(new THREE.MeshStandardMaterial({
      color: parseCssColor(baseHex, '#C2956B'),
      roughness: rough,
      metalness: 0.06
    }));
  }

  function buildBookshelfUnit(opts, helpers) {
    var bayW = opts.bayWidth || 1.48;
    var compH = opts.compartmentHeight || 0.34;
    var compD = opts.compartmentDepth || 0.28;
    var boardT = opts.boardThickness || 0.026;
    var compCount = opts.compartmentsPerBay || 3;
    var structure = opts.structure || { hasSidePanels: true, hasBackPanel: true };
    var mat = createWoodOrPaintMaterial(opts.material, helpers);

    var totalH = compCount * compH + (compCount + 1) * boardT;
    var group = new THREE.Group();

    // Horizontal planks (top + dividers + bottom)
    var plankGeo = helpers.trackGeo(new THREE.BoxGeometry(bayW, boardT, compD));
    for (var i = 0; i <= compCount; i++) {
      var plank = new THREE.Mesh(plankGeo, mat);
      var y = -totalH * 0.5 + boardT * 0.5 + i * (compH + boardT);
      plank.position.set(0, y, 0);
      plank.castShadow = true;
      plank.receiveShadow = true;
      group.add(plank);
    }

    if (structure.hasSidePanels !== false) {
      var sideGeo = helpers.trackGeo(new THREE.BoxGeometry(boardT, totalH, compD));
      var leftWall = new THREE.Mesh(sideGeo, mat);
      leftWall.position.set(-bayW * 0.5 + boardT * 0.5, 0, 0);
      leftWall.castShadow = true;
      leftWall.receiveShadow = true;
      group.add(leftWall);

      var rightWall = new THREE.Mesh(sideGeo, mat);
      rightWall.position.set(bayW * 0.5 - boardT * 0.5, 0, 0);
      rightWall.castShadow = true;
      rightWall.receiveShadow = true;
      group.add(rightWall);
    }

    if (structure.hasBackPanel !== false) {
      var backGeo = helpers.trackGeo(new THREE.BoxGeometry(bayW - boardT * 0.5, totalH - boardT * 0.5, 0.016));
      var backPanel = new THREE.Mesh(backGeo, mat);
      backPanel.position.set(0, 0, -compD * 0.5 + 0.008);
      backPanel.receiveShadow = true;
      group.add(backPanel);
    }

    return { group: group, totalHeight: totalH };
  }

  function applyShelfLightingMood(lights, lightingCfg, isDark) {
    if (!lightingCfg) return;
    var keyHex = lightingCfg.tintHex || (isDark ? '#D9D2FF' : '#FFF6E9');
    if (lights.sunLight) {
      lights.sunLight.color = parseCssColor(keyHex, '#FFF6E9');
      lights.sunLight.intensity = lightingCfg.keyIntensity || (isDark ? 1.45 : 1.85);
    }
    if (lights.hemiLight) {
      lights.hemiLight.intensity = lightingCfg.ambientIntensity || (isDark ? 0.8 : 1.0);
    }
  }

  window.Booklynn3DBookshelfModule = {
    textures: {
      makeBookSpineTexture: makeBookSpineTexture,
      makeCoverFaceTexture: makeCoverFaceTexture,
      makeEdgeTexture: makeEdgeTexture
    },
    buildGalleryScene: function (helpers, data) {
      var isDark = !!data.isDark;
      var shelves = Array.isArray(data.shelves) ? data.shelves : [];
      helpers.scene.background = new THREE.Color(isDark ? 0x171226 : 0xf2ecfb);

      var floorMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: isDark ? 0x221b3b : 0xe5d8f7,
        roughness: 0.9,
        metalness: 0.02
      }));
      var floor = new THREE.Mesh(helpers.trackGeo(new THREE.PlaneGeometry(24, 14)), floorMat);
      floor.rotation.x = -Math.PI * 0.5;
      floor.position.y = -0.68;
      floor.receiveShadow = true;
      helpers.scene.add(floor);

      var unitCount = Math.max(1, shelves.length);
      var spacing = 1.75;
      var selectedIdx = Math.max(0, Math.min(unitCount - 1, data.focusedIndex || 0));

      for (var i = 0; i < unitCount; i++) {
        var shelfItem = shelves[i] || { id: 'empty', name: 'Personal Gallery', material: null, books: [] };
        var bx = i * spacing;
        var built = buildBookshelfUnit({
          bayWidth: 1.38,
          compartmentHeight: 0.30,
          compartmentDepth: 0.25,
          boardThickness: 0.024,
          compartmentsPerBay: 3,
          material: shelfItem.material || { baseColor: '#C2956B', trimColor: '#9C724E', woodGrain: true, roughness: 0.72 },
          structure: shelfItem.structure || { hasSidePanels: true, hasBackPanel: true }
        }, helpers);
        built.group.position.set(bx, -0.05, 0);
        helpers.scene.add(built.group);

        // Hit collider box for clean shelf selection raycasting
        var hitMat = helpers.trackMat(new THREE.MeshBasicMaterial({ transparent: true, opacity: 0.0, depthWrite: false }));
        var hitMesh = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(1.38, built.totalHeight, 0.32)), hitMat);
        hitMesh.position.set(bx, -0.05, 0);
        hitMesh.userData = { pickType: 'shelf', shelfId: shelfItem.id, index: i, name: shelfItem.name };
        helpers.scene.add(hitMesh);
        helpers.interactiveObjects.push(hitMesh);

        // Place representative books cleanly inside compartments
        var previewBooks = Array.isArray(shelfItem.books) ? shelfItem.books.slice(0, 12) : [];
        var curX = -0.52;
        var comp = 0;
        for (var b = 0; b < previewBooks.length; b++) {
          var bSpec = previewBooks[b];
          var vol = buildShelfBookVolume(bSpec, helpers);
          var bw = bSpec.thickness || 0.036;
          var bh = bSpec.height || 0.22;
          if (curX + bw > 0.54) {
            comp = (comp + 1) % 3;
            curX = -0.52;
          }
          var floorY = -built.totalHeight * 0.5 + 0.024 + (2 - comp) * (0.30 + 0.024);
          vol.position.set(bx + curX + bw * 0.5, -0.05 + floorY + bh * 0.5, 0.01);
          vol.rotation.y = -Math.PI * 0.5;
          vol.userData = { pickType: 'shelf', shelfId: shelfItem.id, index: i, name: shelfItem.name };
          helpers.scene.add(vol);
          helpers.interactiveObjects.push(vol);
          curX += bw + 0.008;
        }
      }

      var targetX = selectedIdx * spacing;
      helpers.camCurrentPos.set(targetX + 0.15, 0.42, 2.55);
      helpers.camTargetPos.set(targetX + 0.15, 0.36, 2.35);
      helpers.lookCurrent.set(targetX, 0.0, 0);
      helpers.lookTarget.set(targetX, 0.0, 0);

      return {
        type: 'bookshelfGallery',
        spacing: spacing,
        selectedIndex: selectedIdx,
        setFocusIndex: function (idx) {
          selectedIdx = Math.max(0, Math.min(unitCount - 1, idx || 0));
          var fx = selectedIdx * spacing;
          helpers.camTargetPos.set(fx + 0.15, 0.36, 2.35);
          helpers.lookTarget.set(fx, 0.0, 0);
        }
      };
    },

    buildDetailScene: function (helpers, data) {
      var isDark = !!data.isDark;
      var collectionMode = data.mode || 'custom';
      var bgColor = collectionMode === 'dnf'
          ? (isDark ? 0x161420 : 0xebe8f0)
          : collectionMode === 'completed'
              ? (isDark ? 0x1a142c : 0xf5effc)
              : (isDark ? 0x171226 : 0xf2ecfb);
      helpers.scene.background = new THREE.Color(bgColor);

      applyShelfLightingMood(helpers.lights, data.lighting, isDark);

      var floorMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: isDark ? 0x201936 : 0xe4daf4,
        roughness: 0.9,
        metalness: 0.02
      }));
      var floor = new THREE.Mesh(helpers.trackGeo(new THREE.PlaneGeometry(24, 14)), floorMat);
      floor.rotation.x = -Math.PI * 0.5;
      floor.position.y = -0.66;
      floor.receiveShadow = true;
      helpers.scene.add(floor);

      var totalBays = Math.max(1, data.totalBays || 1);
      var activeBay = Math.max(0, Math.min(totalBays - 1, data.activeBay || 0));
      var baySpacing = 1.72;

      for (var b = 0; b < totalBays; b++) {
        var unit = buildBookshelfUnit({
          bayWidth: data.bayWidthM || 1.48,
          compartmentHeight: data.compartmentHeightM || 0.34,
          compartmentDepth: data.compartmentDepthM || 0.28,
          boardThickness: data.boardThicknessM || 0.026,
          compartmentsPerBay: data.compartmentsPerBay || 3,
          material: data.material,
          structure: data.structure
        }, helpers);
        unit.group.position.set(b * baySpacing, 0.0, 0);
        helpers.scene.add(unit.group);
      }

      // Instantiate individual interactive physical book meshes using ShelfLayoutEngine transforms
      var placements = Array.isArray(data.placements) ? data.placements : [];
      var bookEntries = {};
      var baseZoom = 2.05;

      placements.forEach(function (p) {
        var mesh = buildShelfBookVolume(p, helpers);
        var px = (p.bayIndex || 0) * baySpacing + (p.x || 0);
        var py = p.y || 0;
        var pz = p.z || 0;
        mesh.position.set(px, py, pz);
        mesh.rotation.set(p.rotX || 0, p.rotY || 0, p.rotZ || 0);
        mesh.userData = { pickType: 'book', bookId: p.bookId, title: p.title };
        helpers.scene.add(mesh);
        helpers.interactiveObjects.push(mesh);

        bookEntries[p.bookId] = {
          mesh: mesh,
          restPos: new THREE.Vector3(px, py, pz),
          restRot: new THREE.Euler(p.rotX || 0, p.rotY || 0, p.rotZ || 0),
          isFrontFacing: p.orientation === 'cover_facing'
        };
      });

      var inspectedId = null;
      var inspectRot = new THREE.Euler(0, 0, 0);

      function focusBay(bayIdx) {
        activeBay = Math.max(0, Math.min(totalBays - 1, bayIdx || 0));
        var bx = activeBay * baySpacing;
        helpers.camTargetPos.set(bx, 0.16, baseZoom);
        helpers.lookTarget.set(bx, 0.02, 0);
      }

      focusBay(activeBay);
      helpers.camCurrentPos.copy(helpers.camTargetPos);
      helpers.lookCurrent.copy(helpers.lookTarget);

      return {
        type: 'bookshelfDetail',
        setBay: focusBay,
        inspectBook: function (bookId) {
          inspectedId = bookId || null;
          inspectRot.set(-0.08, -0.35, 0);
          if (inspectedId && bookEntries[inspectedId]) {
            var bx = activeBay * baySpacing;
            helpers.camTargetPos.set(bx, 0.12, 1.45);
            helpers.lookTarget.set(bx, 0.05, 0.55);
          } else {
            focusBay(activeBay);
          }
        },
        rotateInspected: function (dx, dy, dz) {
          if (!inspectedId) return;
          inspectRot.y += (dx || 0) * 0.012;
          inspectRot.x = Math.max(-1.2, Math.min(1.2, inspectRot.x + (dy || 0) * 0.012));
          inspectRot.z = Math.max(-1.2, Math.min(1.2, inspectRot.z + (dz || 0) * 0.012));
        },
        zoom: function (scaleDelta) {
          baseZoom = Math.max(1.25, Math.min(3.4, baseZoom * (1 / Math.max(0.5, scaleDelta || 1))));
          if (!inspectedId) {
            focusBay(activeBay);
          }
        },
        resetCamera: function () {
          baseZoom = 2.05;
          inspectedId = null;
          focusBay(activeBay);
        },
        update: function (dt, t, reducedMotion) {
          var alpha = reducedMotion ? 1.0 : Math.min(1.0, dt * 8.0);
          var bx = activeBay * baySpacing;
          Object.keys(bookEntries).forEach(function (id) {
            var entry = bookEntries[id];
            if (id === inspectedId) {
              var inspectPos = new THREE.Vector3(bx, 0.05, 0.65);
              entry.mesh.position.lerp(inspectPos, alpha);
              entry.mesh.rotation.x += (inspectRot.x - entry.mesh.rotation.x) * alpha;
              entry.mesh.rotation.y += (inspectRot.y - entry.mesh.rotation.y) * alpha;
              entry.mesh.rotation.z += (inspectRot.z - entry.mesh.rotation.z) * alpha;
            } else {
              entry.mesh.position.lerp(entry.restPos, alpha);
              entry.mesh.rotation.x += (entry.restRot.x - entry.mesh.rotation.x) * alpha;
              entry.mesh.rotation.y += (entry.restRot.y - entry.mesh.rotation.y) * alpha;
              entry.mesh.rotation.z += (entry.restRot.z - entry.mesh.rotation.z) * alpha;
            }
          });
        }
      };
    },

    buildReadingDeskScene: function (helpers, data) {
      var isDark = !!data.isDark;
      helpers.scene.background = new THREE.Color(isDark ? 0x181326 : 0xf4eefb);

      var oakMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        map: helpers.makeWoodTexture(isDark ? '#54382A' : '#B7855C', isDark ? '#38241A' : '#8B603F'),
        roughness: 0.62,
        metalness: 0.04
      }));
      var desk = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(2.3, 0.08, 1.15)), oakMat);
      desk.position.set(0, -0.34, 0);
      desk.receiveShadow = true;
      desk.castShadow = true;
      helpers.scene.add(desk);

      // Brass reading lamp illuminating active books
      var brassMat = helpers.trackMat(new THREE.MeshStandardMaterial({ color: '#D4A84F', roughness: 0.25, metalness: 0.85 }));
      var base = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.11, 0.13, 0.03, 24)), brassMat);
      base.position.set(-0.78, -0.28, -0.25);
      helpers.scene.add(base);
      var stem = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.015, 0.018, 0.56, 12)), brassMat);
      stem.position.set(-0.78, 0.0, -0.25);
      helpers.scene.add(stem);
      var shade = new THREE.Mesh(helpers.trackGeo(new THREE.ConeGeometry(0.14, 0.13, 20)), brassMat);
      shade.position.set(-0.68, 0.28, -0.22);
      shade.rotation.z = -0.38;
      helpers.scene.add(shade);

      if (helpers.lights.accentLight) {
        helpers.lights.accentLight.position.set(-0.62, 0.22, -0.15);
        helpers.lights.accentLight.intensity = 2.8;
      }

      var books = Array.isArray(data.books) ? data.books.slice(0, 8) : [];
      var bookEntries = {};
      var startX = -((books.length - 1) * 0.24) * 0.5;

      books.forEach(function (bSpec, idx) {
        var mesh = buildShelfBookVolume(bSpec, helpers);
        var x = startX + idx * 0.24;
        var y = -0.30 + (bSpec.height || 0.23) * 0.5;
        var z = (idx === 0) ? 0.12 : -0.12 + (idx % 2) * 0.08;
        mesh.position.set(x, y, z);
        mesh.rotation.y = (idx === 0) ? -0.22 : -0.45;
        mesh.userData = { pickType: 'book', bookId: bSpec.bookId, title: bSpec.title };
        helpers.scene.add(mesh);
        helpers.interactiveObjects.push(mesh);

        bookEntries[bSpec.bookId] = {
          mesh: mesh,
          restPos: mesh.position.clone(),
          restRot: mesh.rotation.clone()
        };
      });

      var inspectedId = null;
      var inspectRot = new THREE.Euler(-0.08, -0.30, 0);

      helpers.camCurrentPos.set(0.05, 0.45, 1.55);
      helpers.camTargetPos.set(0.0, 0.34, 1.38);
      helpers.lookCurrent.set(0, -0.12, 0);
      helpers.lookTarget.set(0, -0.12, 0);

      return {
        type: 'readingDesk',
        inspectBook: function (bookId) {
          inspectedId = bookId || null;
          inspectRot.set(-0.08, -0.30, 0);
        },
        rotateInspected: function (dx, dy, dz) {
          if (!inspectedId) return;
          inspectRot.y += (dx || 0) * 0.012;
          inspectRot.x = Math.max(-1.2, Math.min(1.2, inspectRot.x + (dy || 0) * 0.012));
          inspectRot.z = Math.max(-1.2, Math.min(1.2, inspectRot.z + (dz || 0) * 0.012));
        },
        resetCamera: function () {
          inspectedId = null;
          helpers.camTargetPos.set(0.0, 0.34, 1.38);
          helpers.lookTarget.set(0, -0.12, 0);
        },
        update: function (dt, t, reducedMotion) {
          var alpha = reducedMotion ? 1.0 : Math.min(1.0, dt * 8.0);
          Object.keys(bookEntries).forEach(function (id) {
            var entry = bookEntries[id];
            if (id === inspectedId) {
              var inspectPos = new THREE.Vector3(0, 0.02, 0.55);
              entry.mesh.position.lerp(inspectPos, alpha);
              entry.mesh.rotation.x += (inspectRot.x - entry.mesh.rotation.x) * alpha;
              entry.mesh.rotation.y += (inspectRot.y - entry.mesh.rotation.y) * alpha;
              entry.mesh.rotation.z += (inspectRot.z - entry.mesh.rotation.z) * alpha;
            } else {
              entry.mesh.position.lerp(entry.restPos, alpha);
              entry.mesh.rotation.x += (entry.restRot.x - entry.mesh.rotation.x) * alpha;
              entry.mesh.rotation.y += (entry.restRot.y - entry.mesh.rotation.y) * alpha;
              entry.mesh.rotation.z += (entry.restRot.z - entry.mesh.rotation.z) * alpha;
            }
          });
        }
      };
    },

    buildDnfCinematicScene: function (helpers, data) {
      helpers.scene.background = new THREE.Color(0x120e1c);
      var pedestalMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: 0x1f1930,
        roughness: 0.85,
        metalness: 0.08
      }));
      var pedestal = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(1.1, 1.25, 0.06, 36)), pedestalMat);
      pedestal.position.set(0, -0.78, 0);
      pedestal.receiveShadow = true;
      helpers.scene.add(pedestal);

      var bSpec = data.book || {};
      var articulatedBook = helpers.buildPhysicalBook({
        width: 0.86,
        height: 1.26,
        thickness: Math.max(0.16, Math.min(0.32, (bSpec.thickness || 0.036) * 5.0)),
        coverColor: bSpec.frontColor || '#4B367C',
        foilColor: bSpec.foilColor || '#F6D98E'
      });
      helpers.scene.add(articulatedBook.root);

      var stage = typeof data.stage === 'number' ? data.stage : 0; // 0: intro, 1: orbit, 2: closing, 3: archived
      var manualRot = new THREE.Euler(-0.18, -0.35, 0.0);

      helpers.camCurrentPos.set(0.0, 0.42, 2.75);
      helpers.camTargetPos.set(0.12, 0.36, 2.25);
      helpers.lookCurrent.set(0, 0.0, 0);
      helpers.lookTarget.set(0, 0.0, 0);

      if (helpers.lights.accentLight) {
        helpers.lights.accentLight.color = new THREE.Color('#FFAD5C');
        helpers.lights.accentLight.intensity = 3.0;
      }

      return {
        type: 'dnfCinematic',
        setStage: function (nextStage) {
          stage = Math.max(0, Math.min(4, nextStage || 0));
          if (stage === 0) {
            helpers.camTargetPos.set(0.12, 0.36, 2.35);
          } else if (stage === 1) {
            helpers.camTargetPos.set(-0.22, 0.42, 2.10);
          } else if (stage === 2) {
            helpers.camTargetPos.set(0.0, 0.28, 2.25);
          } else if (stage >= 3) {
            helpers.camTargetPos.set(0.0, 0.55, 2.85);
          }
        },
        rotateInspected: function (dx, dy) {
          manualRot.y += (dx || 0) * 0.01;
          manualRot.x = Math.max(-0.8, Math.min(0.8, manualRot.x + (dy || 0) * 0.01));
        },
        update: function (dt, t, reducedMotion) {
          if (stage === 0) {
            articulatedBook.setPose(reducedMotion ? 0.5 : Math.min(0.7, t * 0.55), 0.15);
            articulatedBook.root.rotation.y = manualRot.y + (reducedMotion ? 0 : Math.sin(t * 0.6) * 0.25);
            articulatedBook.root.rotation.x = manualRot.x;
          } else if (stage === 1) {
            articulatedBook.setPose(0.55, reducedMotion ? 0.3 : (Math.sin(t * 0.9) + 1) * 0.35);
            articulatedBook.root.rotation.y = manualRot.y + (reducedMotion ? 0 : t * 0.55);
            articulatedBook.root.rotation.x = manualRot.x;
          } else if (stage === 2) {
            articulatedBook.setPose(0.04, 0.0);
            articulatedBook.root.rotation.y = manualRot.y;
            articulatedBook.root.rotation.x = manualRot.x;
            if (helpers.lights.accentLight) {
              helpers.lights.accentLight.intensity = 1.65;
            }
          } else {
            articulatedBook.setPose(0.0, 0.0);
            articulatedBook.root.position.y = Math.max(-0.18, articulatedBook.root.position.y - dt * 0.12);
            articulatedBook.root.rotation.y = -0.5;
            if (helpers.lights.accentLight) {
              helpers.lights.accentLight.color = new THREE.Color('#B59AE8');
              helpers.lights.accentLight.intensity = 1.4;
            }
          }
        }
      };
    }
  };
})();
