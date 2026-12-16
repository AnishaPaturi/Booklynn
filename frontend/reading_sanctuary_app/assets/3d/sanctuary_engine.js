(function () {
  'use strict';

  var renderer = null;
  var scene = null;
  var camera = null;
  var raycaster = new THREE.Raycaster();
  var pointer = new THREE.Vector2();
  var rafId = null;
  var clock = new THREE.Clock();
  var isPaused = false;
  var reducedMotion = false;
  var minFrameIntervalMs = 0;
  var lastRenderMs = 0;
  var activeSceneName = '';
  var activeStep = 0;

  // Resource tracking for strict disposal
  var trackedGeometries = [];
  var trackedMaterials = [];
  var trackedTextures = [];
  var interactiveObjects = [];

  // Shared lights
  var hemiLight = null;
  var sunLight = null;
  var accentLight = null;

  // Camera rig state
  var camCurrentPos = new THREE.Vector3(0, 0.5, 3.2);
  var camTargetPos = new THREE.Vector3(0, 0.5, 3.2);
  var lookCurrent = new THREE.Vector3(0, 0, 0);
  var lookTarget = new THREE.Vector3(0, 0, 0);
  var dragYaw = 0;
  var dragPitch = 0;
  var targetDragYaw = 0;
  var targetDragPitch = 0;

  // Scene dynamic handles
  var sceneState = {};

  function trackGeo(g) { trackedGeometries.push(g); return g; }
  function trackMat(m) { trackedMaterials.push(m); return m; }
  function trackTex(t) { trackedTextures.push(t); return t; }

  function notifyHost(eventName, payload) {
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('booklynn3d', {
          event: eventName,
          payload: payload || {}
        });
      } else if (window.parent && window.parent !== window) {
        window.parent.postMessage({ source: 'booklynn3d', event: eventName, payload: payload || {} }, '*');
      }
    } catch (_) {}
  }

  function makeLinenCoverTexture(baseHex, foilHex) {
    var canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 384;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = baseHex;
    ctx.fillRect(0, 0, 256, 384);

    // Subtle linen crosshatch texture
    ctx.strokeStyle = 'rgba(255,255,255,0.06)';
    ctx.lineWidth = 1;
    for (var i = 0; i < 384; i += 4) {
      ctx.beginPath(); ctx.moveTo(0, i); ctx.lineTo(256, i); ctx.stroke();
    }
    for (var j = 0; j < 256; j += 4) {
      ctx.beginPath(); ctx.moveTo(j, 0); ctx.lineTo(j, 384); ctx.stroke();
    }

    // Embossed gold border
    ctx.strokeStyle = foilHex;
    ctx.lineWidth = 4;
    ctx.strokeRect(20, 24, 216, 336);
    ctx.lineWidth = 1.5;
    ctx.strokeRect(28, 32, 200, 320);

    // Sanctuary crest diamond
    ctx.save();
    ctx.translate(128, 165);
    ctx.rotate(Math.PI / 4);
    ctx.strokeStyle = foilHex;
    ctx.lineWidth = 3;
    ctx.strokeRect(-32, -32, 64, 64);
    ctx.restore();

    // Open book icon mark inside crest
    ctx.strokeStyle = foilHex;
    ctx.lineWidth = 2.5;
    ctx.beginPath();
    ctx.moveTo(106, 170); ctx.quadraticCurveTo(118, 160, 128, 168);
    ctx.quadraticCurveTo(138, 160, 150, 170);
    ctx.stroke();

    ctx.fillStyle = foilHex;
    ctx.font = 'bold 20px Georgia, serif';
    ctx.textAlign = 'center';
    ctx.fillText('BOOKLYNN', 128, 256);

    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return trackTex(tex);
  }

  function makePageEdgeTexture() {
    var canvas = document.createElement('canvas');
    canvas.width = 64;
    canvas.height = 128;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = '#efe6d4';
    ctx.fillRect(0, 0, 64, 128);
    for (var y = 0; y < 128; y += 3) {
      ctx.fillStyle = (y % 6 === 0) ? '#dfd3bc' : '#f7f0e2';
      ctx.fillRect(0, y, 64, 1);
    }
    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return trackTex(tex);
  }

  function makePrintedPageTexture() {
    var canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 384;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = '#faf3e4';
    ctx.fillRect(0, 0, 256, 384);

    // Chapter rule
    ctx.fillStyle = '#735ee6';
    ctx.fillRect(54, 48, 148, 3);
    ctx.fillStyle = '#53457c';
    ctx.font = 'italic 16px Georgia, serif';
    ctx.textAlign = 'center';
    ctx.fillText('Chapter One', 128, 80);

    // Crisp printed text lines
    ctx.fillStyle = '#4f4668';
    for (var y = 112; y < 332; y += 14) {
      var width = 165 - ((y * 13) % 42);
      ctx.fillRect(36, y, width, 4);
    }
    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return trackTex(tex);
  }

  function makeWoodTexture(baseHex, grainHex) {
    var canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 256;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = baseHex;
    ctx.fillRect(0, 0, 256, 256);
    ctx.strokeStyle = grainHex;
    ctx.lineWidth = 2;
    for (var y = 0; y < 256; y += 8) {
      ctx.beginPath();
      for (var x = 0; x <= 256; x += 16) {
        var wy = y + Math.sin(x * 0.05 + y * 0.1) * 3;
        if (x === 0) ctx.moveTo(x, wy); else ctx.lineTo(x, wy);
      }
      ctx.stroke();
    }
    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.wrapS = THREE.RepeatWrapping;
    tex.wrapT = THREE.RepeatWrapping;
    return trackTex(tex);
  }

  function buildPhysicalBook(opts) {
    opts = opts || {};
    var width = opts.width || 0.92;
    var height = opts.height || 1.32;
    var thickness = opts.thickness || 0.22;
    var coverHex = opts.coverColor || '#5e4bce';
    var foilHex = opts.foilColor || '#ffd166';

    var root = new THREE.Group();
    var boardThick = 0.024;
    var spineRadius = thickness * 0.5;
    var pageW = width - 0.05;
    var pageH = height - 0.07;
    var halfBlock = (thickness - boardThick * 2) * 0.5;

    var coverTex = makeLinenCoverTexture(coverHex, foilHex);
    var coverMat = trackMat(new THREE.MeshStandardMaterial({
      map: coverTex,
      roughness: 0.72,
      metalness: 0.08
    }));
    var spineMat = trackMat(new THREE.MeshStandardMaterial({
      color: coverHex,
      roughness: 0.74,
      metalness: 0.08
    }));
    var foilMat = trackMat(new THREE.MeshStandardMaterial({
      color: foilHex,
      roughness: 0.24,
      metalness: 0.90
    }));
    var edgeMat = trackMat(new THREE.MeshStandardMaterial({
      map: makePageEdgeTexture(),
      roughness: 0.88,
      metalness: 0.0
    }));
    var pageMat = trackMat(new THREE.MeshStandardMaterial({
      map: makePrintedPageTexture(),
      roughness: 0.85,
      metalness: 0.0,
      side: THREE.DoubleSide
    }));

    // Back board
    var backGeo = trackGeo(new THREE.BoxGeometry(width, height, boardThick));
    var backMesh = new THREE.Mesh(backGeo, spineMat);
    backMesh.position.set(width * 0.5, 0, -spineRadius + boardThick * 0.5);
    backMesh.castShadow = true;
    backMesh.receiveShadow = true;
    root.add(backMesh);

    // Right page block
    var rightBlockGeo = trackGeo(new THREE.BoxGeometry(pageW, pageH, halfBlock));
    var rightBlock = new THREE.Mesh(rightBlockGeo, edgeMat);
    rightBlock.position.set(pageW * 0.5 + 0.015, 0, -halfBlock * 0.5);
    rightBlock.castShadow = true;
    rightBlock.receiveShadow = true;
    root.add(rightBlock);

    // Right printed page surface
    var rightFaceGeo = trackGeo(new THREE.PlaneGeometry(pageW, pageH));
    var rightFace = new THREE.Mesh(rightFaceGeo, pageMat);
    rightFace.position.set(pageW * 0.5 + 0.015, 0, 0.004);
    rightFace.receiveShadow = true;
    root.add(rightFace);

    // Curved spine cylinder half + gold spine bands
    var spineGeo = trackGeo(new THREE.CylinderGeometry(
      spineRadius, spineRadius, height, 16, 1, false, Math.PI * 0.5, Math.PI
    ));
    var spineMesh = new THREE.Mesh(spineGeo, spineMat);
    spineMesh.castShadow = true;
    spineMesh.receiveShadow = true;
    root.add(spineMesh);

    [-height * 0.34, height * 0.34].forEach(function (y) {
      var bandGeo = trackGeo(new THREE.CylinderGeometry(
        spineRadius + 0.004, spineRadius + 0.004, 0.036, 16, 1, false, Math.PI * 0.5, Math.PI
      ));
      var band = new THREE.Mesh(bandGeo, foilMat);
      band.position.y = y;
      root.add(band);
    });

    // Hinged front cover pivot
    var frontPivot = new THREE.Group();
    root.add(frontPivot);

    var frontGeo = trackGeo(new THREE.BoxGeometry(width, height, boardThick));
    var frontMats = [spineMat, spineMat, spineMat, spineMat, coverMat, spineMat];
    frontMats.forEach(function (m) { if (trackedMaterials.indexOf(m) === -1) trackMat(m); });
    var frontMesh = new THREE.Mesh(frontGeo, frontMats);
    frontMesh.position.set(width * 0.5, 0, spineRadius - boardThick * 0.5);
    frontMesh.castShadow = true;
    frontMesh.receiveShadow = true;
    frontPivot.add(frontMesh);

    var leftBlockGeo = trackGeo(new THREE.BoxGeometry(pageW, pageH, halfBlock));
    var leftBlock = new THREE.Mesh(leftBlockGeo, edgeMat);
    leftBlock.position.set(pageW * 0.5 + 0.015, 0, halfBlock * 0.5);
    leftBlock.castShadow = true;
    leftBlock.receiveShadow = true;
    frontPivot.add(leftBlock);

    var leftFaceGeo = trackGeo(new THREE.PlaneGeometry(pageW, pageH));
    var leftFace = new THREE.Mesh(leftFaceGeo, pageMat);
    leftFace.position.set(pageW * 0.5 + 0.015, 0, -0.004);
    leftFace.rotation.y = Math.PI;
    frontPivot.add(leftFace);

    // Deformable curved turning leaf pivoting along spine
    var pageSegs = 12;
    var turningGeo = trackGeo(new THREE.PlaneGeometry(pageW * 0.98, pageH * 0.98, pageSegs, 1));
    turningGeo.translate(pageW * 0.49, 0, 0);
    var basePositions = turningGeo.attributes.position.array.slice();
    var turningPivot = new THREE.Group();
    var turningMesh = new THREE.Mesh(turningGeo, pageMat);
    turningMesh.position.set(0.015, 0, 0.012);
    turningMesh.castShadow = true;
    turningPivot.add(turningMesh);
    root.add(turningPivot);

    function setPose(openAmount, pageFlip) {
      var o = Math.max(0, Math.min(1, openAmount));
      frontPivot.rotation.y = -o * Math.PI * 0.85;

      var f = Math.max(0, Math.min(1, pageFlip));
      turningPivot.rotation.y = -f * Math.PI * 0.82;
      // Bend page leaf smoothly as it turns
      var pos = turningGeo.attributes.position;
      var bendAmount = Math.sin(f * Math.PI) * 0.14;
      for (var i = 0; i < pos.count; i++) {
        var bx = basePositions[i * 3];
        var ratio = bx / (pageW * 0.98);
        pos.setZ(i, basePositions[i * 3 + 2] + Math.sin(ratio * Math.PI) * bendAmount);
      }
      pos.needsUpdate = true;
      turningGeo.computeVertexNormals();
    }

    return {
      root: root,
      setPose: setPose
    };
  }

  function clearCurrentScene() {
    interactiveObjects = [];
    sceneState = {};
    if (scene) {
      while (scene.children.length > 0) {
        scene.remove(scene.children[0]);
      }
    }
    trackedGeometries.forEach(function (g) { try { g.dispose(); } catch (_) {} });
    trackedMaterials.forEach(function (m) { try { m.dispose(); } catch (_) {} });
    trackedTextures.forEach(function (t) { try { t.dispose(); } catch (_) {} });
    trackedGeometries = [];
    trackedMaterials = [];
    trackedTextures = [];
  }

  function setupLights(isDark) {
    var sky = isDark ? 0x6f5fd9 : 0xf4ecff;
    var ground = isDark ? 0x1b1530 : 0xdccff4;
    hemiLight = new THREE.HemisphereLight(sky, ground, isDark ? 0.85 : 1.05);
    scene.add(hemiLight);

    sunLight = new THREE.DirectionalLight(isDark ? 0xd9d2ff : 0xfff6e9, isDark ? 1.45 : 1.9);
    sunLight.position.set(2.8, 4.6, 3.4);
    sunLight.castShadow = true;
    sunLight.shadow.mapSize.width = 1024;
    sunLight.shadow.mapSize.height = 1024;
    sunLight.shadow.camera.near = 0.5;
    sunLight.shadow.camera.far = 16;
    sunLight.shadow.camera.left = -4;
    sunLight.shadow.camera.right = 4;
    sunLight.shadow.camera.top = 4;
    sunLight.shadow.camera.bottom = -4;
    sunLight.shadow.bias = -0.0005;
    scene.add(sunLight);

    accentLight = new THREE.PointLight(0xffcb77, isDark ? 3.2 : 2.1, 8.5, 1.6);
    accentLight.position.set(1.2, 1.4, 1.1);
    scene.add(accentLight);
  }

  function buildSplashScene(isDark) {
    scene.background = new THREE.Color(isDark ? 0x171226 : 0xf3ecfb);
    camCurrentPos.set(0.0, 0.52, 3.0);
    camTargetPos.set(0.18, 0.42, 2.55);
    lookCurrent.set(0, 0.0, 0);
    lookTarget.set(-0.08, 0.02, 0);

    var floorMat = trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x221b3b : 0xebe0fa,
      roughness: 0.92,
      metalness: 0.02
    }));
    var plinth = new THREE.Mesh(
      trackGeo(new THREE.CylinderGeometry(1.45, 1.55, 0.06, 40)),
      floorMat
    );
    plinth.position.set(0, -0.86, 0);
    plinth.receiveShadow = true;
    scene.add(plinth);

    var book = buildPhysicalBook({
      width: 0.88,
      height: 1.24,
      thickness: 0.22,
      coverColor: isDark ? '#6a56cc' : '#5c4ac7',
      foilColor: '#ffd166'
    });
    scene.add(book.root);

    sceneState = {
      type: 'splash',
      book: book,
      elapsed: 0
    };
  }

  function buildLandingScene(isDark) {
    scene.background = new THREE.Color(isDark ? 0x161124 : 0xf2ebfb);
    camCurrentPos.set(-0.45, 1.55, 4.7);
    camTargetPos.set(0.22, 1.12, 3.75);
    lookCurrent.set(0, 0.35, -0.2);
    lookTarget.set(0, 0.30, -0.15);

    var oakTex = makeWoodTexture(isDark ? '#704b36' : '#b88860', isDark ? '#573827' : '#9c6e49');
    var walnutTex = makeWoodTexture(isDark ? '#4a3125' : '#734d39', isDark ? '#362218' : '#573827');

    var oakMat = trackMat(new THREE.MeshStandardMaterial({ map: oakTex, roughness: 0.65, metalness: 0.05 }));
    var walnutMat = trackMat(new THREE.MeshStandardMaterial({ map: walnutTex, roughness: 0.60, metalness: 0.05 }));
    var floorMat = trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x1e1834 : 0xe9def8,
      roughness: 0.9
    }));
    var brassMat = trackMat(new THREE.MeshStandardMaterial({ color: '#d8b058', roughness: 0.28, metalness: 0.88 }));
    var bulbMat = trackMat(new THREE.MeshStandardMaterial({
      color: '#fff1bf',
      emissive: '#ffcf6b',
      emissiveIntensity: 1.8,
      roughness: 0.3
    }));
    var ceramicMat = trackMat(new THREE.MeshStandardMaterial({ color: '#ebe3de', roughness: 0.55, metalness: 0.04 }));

    // Sanctuary floor
    var floor = new THREE.Mesh(trackGeo(new THREE.PlaneGeometry(12, 10)), floorMat);
    floor.rotation.x = -Math.PI * 0.5;
    floor.position.y = -0.78;
    floor.receiveShadow = true;
    scene.add(floor);

    // Desk
    var deskTop = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(2.6, 0.09, 1.15)), oakMat);
    deskTop.position.set(0, -0.08, 0.50);
    deskTop.castShadow = true;
    deskTop.receiveShadow = true;
    scene.add(deskTop);

    [[-1.08, 0.06], [1.08, 0.06], [-1.08, 0.92], [1.08, 0.92]].forEach(function (xz) {
      var leg = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(0.042, 0.036, 0.70, 14)), walnutMat);
      leg.position.set(xz[0], -0.43, xz[1]);
      leg.castShadow = true;
      scene.add(leg);
    });

    // Standing Bookshelf
    var shelfZ = -0.88;
    var back = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(2.4, 2.45, 0.06)), walnutMat);
    back.position.set(0, 0.44, shelfZ - 0.18);
    back.receiveShadow = true;
    scene.add(back);

    [-1.16, 1.16].forEach(function (sx) {
      var post = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.08, 2.45, 0.40)), walnutMat);
      post.position.set(sx, 0.44, shelfZ);
      post.castShadow = true;
      post.receiveShadow = true;
      scene.add(post);
    });

    [0.24, 0.86, 1.48].forEach(function (py) {
      var plank = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(2.28, 0.06, 0.36)), oakMat);
      plank.position.set(0, py, shelfZ);
      plank.castShadow = true;
      plank.receiveShadow = true;
      scene.add(plank);
    });

    // Shelf Books with Metadata for Raycast Picking
    var paletteHex = ['#6c5ce7', '#ff9e7d', '#8bd3c7', '#ffd166', '#4f5d95', '#ad5d72'];
    var titles = [
      'The Midnight Study', 'Paper & Lantern', 'Archivist Atlas',
      'Quiet Chapters', 'Letters in Velvet', 'Moonlit Marginalia',
      'Porcelain Skies', 'Golden Spine'
    ];
    var shelfBooks = [];
    var slots = [
      [-0.88, 0.45, 0.10, 0.38, 0.25, 0.05, 0],
      [-0.75, 0.47, 0.09, 0.42, 0.26, 0.0, 1],
      [-0.63, 0.44, 0.11, 0.36, 0.24, -0.05, 2],
      [-0.20, 0.46, 0.10, 0.40, 0.25, 0.0, 3],
      [0.42, 0.46, 0.10, 0.40, 0.25, 0.14, 4],
      [0.64, 0.45, 0.11, 0.38, 0.24, -0.02, 5],
      [-0.82, 1.07, 0.10, 0.39, 0.25, 0.02, 4],
      [-0.68, 1.05, 0.09, 0.35, 0.24, -0.08, 3],
      [0.10, 1.07, 0.10, 0.41, 0.25, 0.0, 0],
      [0.24, 1.06, 0.10, 0.37, 0.24, 0.09, 1],
      [0.72, 1.06, 0.10, 0.37, 0.24, -0.04, 2]
    ];

    slots.forEach(function (s, idx) {
      var bMat = trackMat(new THREE.MeshStandardMaterial({
        color: paletteHex[s[6]],
        roughness: 0.74,
        metalness: 0.06
      }));
      var mesh = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(s[2], s[3], s[4])), bMat);
      mesh.position.set(s[0], s[1], shelfZ);
      mesh.rotation.z = s[5];
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.userData = { pickType: 'book', index: idx, title: titles[idx % titles.length], baseZ: shelfZ, baseTilt: s[5] };
      scene.add(mesh);
      shelfBooks.push(mesh);
      interactiveObjects.push(mesh);
    });

    // Open Showcase Book on Desk
    var deskBook = buildPhysicalBook({
      width: 0.50,
      height: 0.72,
      thickness: 0.13,
      coverColor: '#5c4ac7',
      foilColor: '#ffd166'
    });
    deskBook.root.position.set(-0.08, 0.22, 0.56);
    deskBook.root.rotation.set(-0.96, -0.22, 0.08);
    deskBook.setPose(0.86, 0.22);
    scene.add(deskBook.root);

    // Desk Lamp + Glowing Shade + Ceramic Mug
    var lampBase = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(0.14, 0.16, 0.04, 24)), brassMat);
    lampBase.position.set(0.88, -0.02, 0.34);
    lampBase.castShadow = true;
    scene.add(lampBase);

    var lampStem = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(0.02, 0.02, 0.62, 14)), brassMat);
    lampStem.position.set(0.88, 0.29, 0.34);
    lampStem.castShadow = true;
    scene.add(lampStem);

    var lampShade = new THREE.Mesh(trackGeo(new THREE.ConeGeometry(0.20, 0.22, 24)), brassMat);
    lampShade.position.set(0.82, 0.60, 0.36);
    lampShade.castShadow = true;
    scene.add(lampShade);

    var bulb = new THREE.Mesh(trackGeo(new THREE.SphereGeometry(0.07, 16, 16)), bulbMat);
    bulb.position.set(0.82, 0.53, 0.36);
    bulb.userData = { pickType: 'lamp' };
    scene.add(bulb);
    interactiveObjects.push(bulb);

    var mug = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(0.08, 0.072, 0.16, 20)), ceramicMat);
    mug.position.set(-0.84, 0.04, 0.58);
    mug.castShadow = true;
    scene.add(mug);

    sceneState = {
      type: 'landing',
      deskBook: deskBook,
      shelfBooks: shelfBooks,
      selectedIndex: -1,
      warmLamp: true,
      elapsed: 0
    };
  }

  function buildOnboardingScene(isDark, step) {
    scene.background = new THREE.Color(isDark ? 0x161124 : 0xf2ebfb);
    activeStep = Math.max(0, Math.min(4, step || 0));

    var spacing = 6.5;
    var oakTex = makeWoodTexture(isDark ? '#6f4b36' : '#b88860', isDark ? '#543625' : '#9c6e49');
    var walnutTex = makeWoodTexture(isDark ? '#4a3125' : '#734d39', isDark ? '#362218' : '#573827');
    var oakMat = trackMat(new THREE.MeshStandardMaterial({ map: oakTex, roughness: 0.65 }));
    var walnutMat = trackMat(new THREE.MeshStandardMaterial({ map: walnutTex, roughness: 0.60 }));
    var floorMat = trackMat(new THREE.MeshStandardMaterial({ color: isDark ? 0x1e1834 : 0xe9def8, roughness: 0.92 }));
    var accentMat = trackMat(new THREE.MeshStandardMaterial({ color: '#6c5ce7', roughness: 0.58 }));
    var coralMat = trackMat(new THREE.MeshStandardMaterial({ color: '#ff9e7d', roughness: 0.60 }));
    var mintMat = trackMat(new THREE.MeshStandardMaterial({ color: '#8bd3c7', roughness: 0.60 }));
    var goldMat = trackMat(new THREE.MeshStandardMaterial({ color: '#ffd166', roughness: 0.25, metalness: 0.88 }));

    var floor = new THREE.Mesh(trackGeo(new THREE.PlaneGeometry(38, 10)), floorMat);
    floor.rotation.x = -Math.PI * 0.5;
    floor.position.set(spacing * 2, -0.74, 0);
    floor.receiveShadow = true;
    scene.add(floor);

    // Zone 1: Personal Library + Sliding Books
    var z1 = 0 * spacing;
    var back1 = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(2.1, 1.85, 0.06)), walnutMat);
    back1.position.set(z1, 0.22, -0.35);
    scene.add(back1);
    [-0.30, 0.26, 0.82].forEach(function (py) {
      var plank = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(2.05, 0.06, 0.38)), oakMat);
      plank.position.set(z1, py, -0.15);
      plank.receiveShadow = true;
      scene.add(plank);
    });
    var mats = [accentMat, coralMat, mintMat, goldMat];
    for (var i = 0; i < 6; i++) {
      var sb = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.12, 0.40, 0.25)), mats[i % 4]);
      sb.position.set(z1 - 0.66 + i * 0.16, -0.07, -0.15);
      sb.castShadow = true;
      scene.add(sb);
    }
    var slidingBooks = [];
    for (var j = 0; j < 3; j++) {
      var gb = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.13, 0.41, 0.26)), mats[(j + 1) % 4]);
      gb.castShadow = true;
      scene.add(gb);
      slidingBooks.push(gb);
    }

    // Zone 2: Reading Experience (Open Book + Turning Page + Bookmark)
    var z2 = 1 * spacing;
    var desk2 = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(1.05, 1.10, 0.08, 32)), oakMat);
    desk2.position.set(z2, -0.60, 0);
    desk2.receiveShadow = true;
    scene.add(desk2);
    var readingBook = buildPhysicalBook({ width: 0.72, height: 1.0, thickness: 0.16 });
    readingBook.root.position.set(z2 - 0.06, 0.06, 0.10);
    readingBook.root.rotation.set(-0.75, -0.18, 0.05);
    scene.add(readingBook.root);
    var bookmark = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.10, 0.36, 0.02)), coralMat);
    scene.add(bookmark);

    // Zone 3: Listen to Books (Headphones + Equalizer Bars)
    var z3 = 2 * spacing;
    var plinth3 = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(1.9, 0.12, 1.15)), walnutMat);
    plinth3.position.set(z3, -0.60, 0);
    plinth3.receiveShadow = true;
    scene.add(plinth3);
    var hpGroup = new THREE.Group();
    var band = new THREE.Mesh(trackGeo(new THREE.TorusGeometry(0.32, 0.04, 12, 28, Math.PI)), goldMat);
    hpGroup.add(band);
    [-0.32, 0.32].forEach(function (cx) {
      var cup = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(0.15, 0.15, 0.12, 20)), accentMat);
      cup.position.set(cx, -0.02, 0);
      cup.rotation.z = Math.PI * 0.5;
      cup.castShadow = true;
      hpGroup.add(cup);
    });
    scene.add(hpGroup);
    var audioBars = [];
    for (var a = 0; a < 5; a++) {
      var bar = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(0.05, 0.05, 0.5, 16)), mats[a % 4]);
      bar.castShadow = true;
      scene.add(bar);
      audioBars.push(bar);
    }

    // Zone 4: Reading Growth (3D Charts + Golden Streak Ring)
    var z4 = 3 * spacing;
    var plinth4 = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(2.0, 0.12, 1.1)), oakMat);
    plinth4.position.set(z4, -0.60, 0);
    plinth4.receiveShadow = true;
    scene.add(plinth4);
    var chartBars = [];
    var barH = [0.46, 0.74, 1.02, 1.28];
    for (var b = 0; b < 4; b++) {
      var col = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(0.24, barH[b], 0.24)), mats[b]);
      col.castShadow = true;
      scene.add(col);
      chartBars.push({ mesh: col, height: barH[b], index: b });
    }
    var streakRing = new THREE.Mesh(trackGeo(new THREE.TorusGeometry(0.24, 0.055, 16, 36)), goldMat);
    streakRing.castShadow = true;
    scene.add(streakRing);

    // Zone 5: Enter Reading Sanctuary
    var z5 = 4 * spacing;
    var stage5 = new THREE.Mesh(trackGeo(new THREE.CylinderGeometry(1.25, 1.35, 0.14, 36)), oakMat);
    stage5.position.set(z5, -0.60, 0);
    stage5.receiveShadow = true;
    scene.add(stage5);
    var sanctuaryBook = buildPhysicalBook({ width: 0.68, height: 0.96, thickness: 0.16 });
    scene.add(sanctuaryBook.root);

    sceneState = {
      type: 'onboarding',
      spacing: spacing,
      slidingBooks: slidingBooks,
      readingBook: readingBook,
      bookmark: bookmark,
      hpGroup: hpGroup,
      audioBars: audioBars,
      chartBars: chartBars,
      streakRing: streakRing,
      sanctuaryBook: sanctuaryBook,
      elapsed: 0
    };
    snapOnboardingCamera(activeStep);
  }

  function snapOnboardingCamera(step) {
    var x = step * 6.5;
    camCurrentPos.set(x + 0.18, 0.90, 3.15);
    camTargetPos.copy(camCurrentPos);
    lookCurrent.set(x, 0.18, 0);
    lookTarget.copy(lookCurrent);
  }

  function setOnboardingStep(step) {
    activeStep = Math.max(0, Math.min(4, step || 0));
    var x = activeStep * 6.5;
    camTargetPos.set(x + 0.18, 0.90, 3.15);
    lookTarget.set(x, 0.18, 0);
    targetDragYaw = 0;
    targetDragPitch = 0;
    if (accentLight) {
      accentLight.position.set(x + 1.1, 1.5, 1.1);
    }
    if (reducedMotion) {
      camCurrentPos.copy(camTargetPos);
      lookCurrent.copy(lookTarget);
    }
  }

  function collectionArtwork(book, side) {
    var canvas = document.createElement('canvas');
    canvas.width = side === 'spine' ? 128 : 384;
    canvas.height = 576;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = book.color || '#4a356d';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.fillStyle = 'rgba(0,0,0,0.24)';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.strokeStyle = '#e9d6a6';
    ctx.lineWidth = 2;
    ctx.strokeRect(10, 10, canvas.width - 20, canvas.height - 20);
    ctx.fillStyle = '#fff4dc';
    ctx.textBaseline = 'middle';
    if (side === 'spine') {
      ctx.translate(canvas.width / 2, canvas.height / 2);
      ctx.rotate(Math.PI / 2);
      ctx.textAlign = 'center';
      ctx.font = 'bold 32px Georgia';
      ctx.fillText(book.title || '', 0, -13, 510);
      ctx.font = '21px Georgia';
      ctx.fillText(book.author || '', 0, 24, 450);
    } else {
      ctx.font = 'bold 39px Georgia';
      drawBookLines(ctx, book.title, 52, 122, 280, 49, 5);
      ctx.font = '24px Georgia';
      drawBookLines(ctx, book.author, 52, 382, 280, 32, 2);
      if (side === 'back' && book.description) {
        ctx.font = '20px Georgia';
        drawBookLines(ctx, book.description, 52, 251, 280, 25, 4);
      }
    }
    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return trackTex(tex);
  }

  function drawBookLines(ctx, text, x, y, width, lineHeight, maxLines) {
    var words = String(text || '').trim().split(/\s+/);
    var lines = [];
    var line = '';
    words.forEach(function (word) {
      var next = line ? line + ' ' + word : word;
      if (line && ctx.measureText(next).width > width) {
        lines.push(line);
        line = word;
      } else {
        line = next;
      }
    });
    if (line) lines.push(line);
    lines.slice(0, maxLines).forEach(function (value, index) {
      if (index === maxLines - 1 && lines.length > maxLines) value += '…';
      ctx.fillText(value, x, y + index * lineHeight, width);
    });
  }

  function buildCollectionScene(isDark, collection) {
    collection = collection || {};
    var mode = collection.mode;
    var books = collection.books || [];
    var listening = mode === 'listening';
    var deskStudio = mode === 'writingStudio' || mode === 'voiceoverStudio';
    var focus = mode === 'studio' || listening || deskStudio;
    var home = mode === 'home' || mode === 'profile' || listening || deskStudio;
    var letters = mode === 'correspondence';
    var display = mode === 'favorites' || mode === 'discover' || mode === 'audioLibrary' || letters;
    var archive = mode === 'archive';
    scene.background = new THREE.Color(isDark ? 0x211833 : archive ? 0xe9dfd6 : 0xeee4f4);
    var color = archive ? 0x62473d : display ? 0x715177 : 0x87604b;
    var wood = trackMat(new THREE.MeshStandardMaterial({ color: color, roughness: 0.84 }));
    var wall = trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x3a294c : 0xb9a1c5, roughness: 0.95
    }));
    var paper = trackMat(new THREE.MeshStandardMaterial({ map: makePageEdgeTexture(), roughness: 0.91 }));
    function box(w, h, d, x, y, z, mat) {
      var mesh = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(w, h, d)), mat);
      mesh.position.set(x, y, z);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      scene.add(mesh);
      return mesh;
    }
    box(4.7, 0.13, 3.6, 0, -1.14, 0.12, wood);
    box(4.7, 3.15, 0.14, 0, 0.37, -1.08, wall);
    var rows = !home && !focus && books.length > 4 ? 2 : 1;
    for (var row = 0; row < rows; row++) {
      box(3.8, 0.12, 0.78, 0, -0.76 + row * 1.06, -0.17, wood);
    }
    if (!focus) {
      [-1.9, 1.9].forEach(function (x) { box(0.11, 2.35, 0.83, x, 0.17, -0.22, wood); });
    }
    if (home || letters) {
      box(1.18, 0.10, 0.71, 1.10, -0.22, 0.73, wood);
      box(0.08, 0.85, 0.08, 1.60, -0.67, 0.94, wood);
      box(0.08, 0.85, 0.08, 0.61, -0.67, 0.94, wood);
      var lampMat = trackMat(new THREE.MeshStandardMaterial({ color: 0xd8a56d, metalness: 0.35, roughness: 0.5 }));
      box(0.05, 0.62, 0.05, 1.50, 0.11, 0.77, lampMat);
      var shade = new THREE.Mesh(trackGeo(new THREE.ConeGeometry(0.23, 0.22, 24)), lampMat);
      shade.position.set(1.50, 0.45, 0.77);
      scene.add(shade);
      accentLight.position.set(1.5, 0.32, 1.01);
    }
    var groups = books.map(function (book, index) {
      var root = new THREE.Group();
      var base = trackMat(new THREE.MeshStandardMaterial({ color: book.color, roughness: 0.79 }));
      var front = trackMat(new THREE.MeshStandardMaterial({ map: collectionArtwork(book, 'front'), roughness: 0.72 }));
      var back = trackMat(new THREE.MeshStandardMaterial({ map: collectionArtwork(book, 'back'), roughness: 0.80 }));
      var spine = trackMat(new THREE.MeshStandardMaterial({ map: collectionArtwork(book, 'spine'), roughness: 0.75 }));
      book.parts.forEach(function (part) {
        var min = part.min, max = part.max, k = 0.0039;
        var materials = part.part === 'pages' ? paper : [base, base, base, base, base, base];
        if (part.part === 'frontCover') materials[4] = front;
        if (part.part === 'backCover') materials[5] = back;
        if (part.part === 'spine') materials[1] = spine;
        var piece = new THREE.Mesh(trackGeo(new THREE.BoxGeometry(
          (max[0] - min[0]) * k, (max[1] - min[1]) * k, (max[2] - min[2]) * k
        )), materials);
        piece.position.set((min[0] + max[0]) * k / 2,
          (min[1] + max[1]) * k / 2, (min[2] + max[2]) * k / 2);
        piece.castShadow = true;
        piece.receiveShadow = true;
        piece.userData = { pickType: 'collectionBook', index: index, id: book.id };
        interactiveObjects.push(piece);
        root.add(piece);
      });
      var x = focus ? 0 : ((index % 4) - (Math.min(4, books.length) - 1) / 2) * 0.83;
      var shelf = index < 4 ? (rows > 1 ? 0.3 : -0.76) : -0.76;
      root.position.set(home && index === 0 ? 0.91 : x,
        (home && index === 0 ? -0.17 : shelf + 0.06) + book.height * 0.0039 / 2,
        home && index === 0 ? 0.72 : -0.08);
      root.rotation.y = focus ? -0.40 : display ? -0.27 : -1.04;
      root.userData = { id: book.id, front: front, position: root.position.clone(), rotation: root.rotation.y };
      scene.add(root);
      return root;
    });
    camCurrentPos.set(0.15, 0.42, Math.max(4.8, 4.5 / camera.aspect));
    camTargetPos.copy(camCurrentPos);
    lookCurrent.set(0, -0.12, 0);
    lookTarget.copy(lookCurrent);
    dragYaw = targetDragYaw = 0;
    dragPitch = targetDragPitch = 0;
    sceneState = { type: 'collection', groups: groups, selected: focus && groups.length ? 0 : -1, listening: listening, playing: false,
      pitch: 0, yaw: 0, roll: 0, scale: 1.0 };
  }

  function updateCollection(alpha) {
    sceneState.groups.forEach(function (root, index) {
      var focused = index === sceneState.selected;
      var origin = root.userData.position;
      root.position.x += ((focused ? 0 : origin.x) - root.position.x) * alpha;
      root.position.y += ((focused ? -0.02 : origin.y) - root.position.y) * alpha;
      root.position.z += ((focused ? camCurrentPos.z - 3.0 : origin.z) - root.position.z) * alpha;
      root.rotation.x += ((focused ? sceneState.pitch : 0) - root.rotation.x) * alpha;
      root.rotation.y += ((focused ? sceneState.yaw : root.userData.rotation) - root.rotation.y) * alpha;
      root.rotation.z += ((focused ? sceneState.roll : 0) - root.rotation.z) * alpha;
      root.scale.setScalar(root.scale.x + ((focused ? sceneState.scale : 1) - root.scale.x) * alpha);
    });
  }

  function animateLoop() {
    if (isPaused || !renderer || !scene || !camera) return;
    rafId = requestAnimationFrame(animateLoop);

    var nowMs = (typeof performance !== 'undefined' && performance.now) ? performance.now() : Date.now();
    if (minFrameIntervalMs > 0 && (nowMs - lastRenderMs) < minFrameIntervalMs) {
      return;
    }
    lastRenderMs = nowMs;
    var dt = Math.min(clock.getDelta(), 0.05);
    var alpha = reducedMotion ? 1.0 : (1.0 - Math.exp(-5.5 * dt));

    camCurrentPos.lerp(camTargetPos, alpha);
    lookCurrent.lerp(lookTarget, alpha);
    dragYaw += (targetDragYaw - dragYaw) * alpha;
    dragPitch += (targetDragPitch - dragPitch) * alpha;

    var spring = reducedMotion ? 1.0 : (1.0 - Math.exp(-1.2 * dt));
    targetDragYaw *= (1.0 - spring * 0.35);
    targetDragPitch *= (1.0 - spring * 0.35);

    // Apply spherical parallax offset around look target
    var offset = camCurrentPos.clone().sub(lookCurrent);
    var r = Math.max(0.5, offset.length());
    var yaw = Math.atan2(offset.x, offset.z) + dragYaw;
    var pitch = Math.max(-1.05, Math.min(1.05, Math.asin(Math.max(-0.9, Math.min(0.9, offset.y / r))) + dragPitch));
    camera.position.set(
      lookCurrent.x + r * Math.cos(pitch) * Math.sin(yaw),
      lookCurrent.y + r * Math.sin(pitch),
      lookCurrent.z + r * Math.cos(pitch) * Math.cos(yaw)
    );
    camera.lookAt(lookCurrent);

    if (sceneState.type) {
      sceneState.elapsed = (sceneState.elapsed || 0) + dt;
      var t = reducedMotion ? 0 : sceneState.elapsed;

      if (sceneState.type === 'collection') {
        updateCollection(alpha);
        if (sceneState.listening && accentLight) {
          var glow = sceneState.playing && !reducedMotion ? 2.6 + Math.sin(t * 2.1) * 0.25 : 1.6;
          accentLight.intensity += (glow - accentLight.intensity) * alpha;
        }
      } else if (sceneState.type === 'splash') {
        var intro = reducedMotion ? 1.0 : Math.min(1.0, t / 1.15);
        var eased = 1 - Math.pow(1 - intro, 3);
        sceneState.book.root.position.set(-0.20 * eased, 0.04 + Math.sin(t * 1.4) * 0.04, 0);
        sceneState.book.root.rotation.set(
          -0.25 + Math.cos(t * 0.7) * 0.04,
          -0.95 + eased * 0.68 + Math.sin(t * 0.85) * 0.08,
          0.04 + Math.sin(t * 0.65) * 0.02
        );
        var openAmt = reducedMotion ? 0.8 : Math.min(1.0, Math.max(0.0, (t - 0.35) / 1.0));
        var flip = reducedMotion ? 0.35 : ((Math.sin(t * 1.15 - 0.5) + 1) * 0.5);
        sceneState.book.setPose(openAmt * 0.86, openAmt > 0.4 ? flip * 0.85 : 0);
      } else if (sceneState.type === 'landing') {
        var pageLoop = reducedMotion ? 0.25 : ((Math.sin(t * 0.9) + 1) * 0.5);
        sceneState.deskBook.root.rotation.y = -0.22 + Math.sin(t * 0.5) * 0.06;
        sceneState.deskBook.setPose(0.86, pageLoop * 0.72);
        sceneState.shelfBooks.forEach(function (mesh, idx) {
          var sel = sceneState.selectedIndex === idx;
          mesh.position.z = mesh.userData.baseZ + (sel ? 0.16 : 0);
          mesh.rotation.y = sel ? Math.sin(t * 2.0) * 0.28 : Math.sin(t * 0.6 + idx * 0.5) * 0.02;
        });
      } else if (sceneState.type === 'onboarding') {
        var sp = sceneState.spacing;
        sceneState.slidingBooks.forEach(function (gb, idx) {
          var cyc = reducedMotion ? 1.0 : ((Math.sin(t * 1.1 - idx * 0.6) + 1) * 0.5);
          gb.position.set(0 * sp - 0.34 + idx * 0.24, 0.49 + (1 - cyc) * 0.08, -0.15 + (1 - cyc) * 0.48);
        });
        sceneState.readingBook.setPose(0.88, ((Math.sin(t * 1.35) + 1) * 0.5) * 0.85);
        sceneState.bookmark.position.set(1 * sp + 0.55, 0.48 + Math.sin(t * 1.5) * 0.05, 0);
        sceneState.bookmark.rotation.y = t * 0.7;

        sceneState.hpGroup.position.set(2 * sp, 0.52 + Math.sin(t * 1.4) * 0.05, 0);
        sceneState.hpGroup.rotation.y = Math.sin(t * 0.7) * 0.28;
        sceneState.audioBars.forEach(function (bar, i) {
          var sc = reducedMotion ? (0.6 + (i % 3) * 0.25) : (0.45 + ((Math.sin(t * 3.5 + i * 0.9) + 1) * 0.55));
          bar.scale.y = sc;
          bar.position.set(2 * sp - 0.34 + i * 0.17, -0.52 + sc * 0.25, 0.25);
        });

        sceneState.chartBars.forEach(function (item) {
          var pulse = reducedMotion ? 1.0 : (0.90 + Math.sin(t * 1.5 + item.index * 0.5) * 0.10);
          item.mesh.scale.y = pulse;
          item.mesh.position.set(3 * sp - 0.48 + item.index * 0.32, -0.54 + item.height * pulse * 0.5, 0);
        });
        sceneState.streakRing.position.set(3 * sp + 0.52, 0.88 + Math.sin(t * 1.7) * 0.05, 0);
        sceneState.streakRing.rotation.y = t * 1.1;

        sceneState.sanctuaryBook.root.position.set(4 * sp - 0.12, 0.16 + Math.sin(t * 1.2) * 0.03, 0.16);
        sceneState.sanctuaryBook.root.rotation.set(-0.24, -0.26 + Math.sin(t * 0.65) * 0.10, 0.04);
        sceneState.sanctuaryBook.setPose(0.80, ((Math.sin(t * 0.95) + 1) * 0.5) * 0.70);
      } else if (typeof sceneState.update === 'function') {
        sceneState.update(dt, t, reducedMotion);
      }
    }

    var shouldRender = true;
    if (sceneState.supportsIdleSleep && typeof sceneState.isActiveMotion === 'function') {
      var camSettling = camCurrentPos.distanceToSquared(camTargetPos) > 1e-6 ||
        Math.abs(targetDragYaw) > 1e-4 || Math.abs(targetDragPitch) > 1e-4;
      shouldRender = sceneState.isActiveMotion() || camSettling || (sceneState.elapsed || 0) < 0.15;
    }
    if (shouldRender) {
      renderer.render(scene, camera);
    }
  }

  function resizeRenderer() {
    if (!renderer || !camera) return;
    var w = Math.max(1, window.innerWidth);
    var h = Math.max(1, window.innerHeight);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setSize(w, h, false);
  }

  function initEngine(opts) {
    opts = opts || {};
    reducedMotion = !!opts.reducedMotion;
    minFrameIntervalMs = (opts.targetFps && opts.targetFps < 60) ? (1000 / Math.max(15, opts.targetFps)) : 0;
    var canvas = document.getElementById('sanctuary-canvas');
    if (!canvas) {
      notifyHost('error', { message: 'Missing WebGL canvas element' });
      return false;
    }

    try {
      renderer = new THREE.WebGLRenderer({
        canvas: canvas,
        antialias: opts.antialias !== false,
        alpha: true,
        powerPreference: 'high-performance'
      });
    } catch (e) {
      notifyHost('error', { message: String(e) });
      return false;
    }

    var dprCap = opts.pixelRatioCap || 2.0;
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, dprCap));
    renderer.outputColorSpace = THREE.SRGBColorSpace;
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.05;
    renderer.shadowMap.enabled = opts.shadows !== false;
    renderer.shadowMap.type = THREE.PCFSoftShadowMap;

    scene = new THREE.Scene();
    camera = new THREE.PerspectiveCamera(42, Math.max(1, window.innerWidth) / Math.max(1, window.innerHeight), 0.1, 60);
    resizeRenderer();
    window.addEventListener('resize', resizeRenderer);
    return true;
  }

  function getModuleHelpers() {
    return {
      scene: scene,
      camera: camera,
      lights: { hemiLight: hemiLight, sunLight: sunLight, accentLight: accentLight },
      camCurrentPos: camCurrentPos,
      camTargetPos: camTargetPos,
      lookCurrent: lookCurrent,
      lookTarget: lookTarget,
      interactiveObjects: interactiveObjects,
      trackGeo: trackGeo,
      trackMat: trackMat,
      trackTex: trackTex,
      makeWoodTexture: makeWoodTexture,
      buildPhysicalBook: buildPhysicalBook
    };
  }

  window.Booklynn3D = {
    loadScene: function (name, opts) {
      opts = opts || {};
      if (!renderer && !initEngine(opts)) return false;
      clearCurrentScene();
      setupLights(!!opts.isDark);
      activeSceneName = name;
      reducedMotion = !!opts.reducedMotion;
      minFrameIntervalMs = (opts.targetFps && opts.targetFps < 60)
        ? (1000 / Math.max(15, opts.targetFps))
        : 0;
      lastRenderMs = 0;
      var mod = window.Booklynn3DBookshelfModule;
      var readMod = window.Booklynn3DReadingModule;
      var analyticsMod = window.Booklynn3DAnalyticsModule;
      var profileMod = window.Booklynn3DProfileModule;
      var sceneData = opts.sceneData || {};
      sceneData.isDark = !!opts.isDark;
      if (name === 'splash') {
        buildSplashScene(!!opts.isDark);
      } else if (name === 'landing') {
        buildLandingScene(!!opts.isDark);
      } else if (name === 'onboarding') {
        buildOnboardingScene(!!opts.isDark, opts.step || 0);
      } else if (name === 'collection') {
        buildCollectionScene(!!opts.isDark, opts.collection);
      } else if (mod && name === 'bookshelfGallery') {
        sceneState = mod.buildGalleryScene(getModuleHelpers(), sceneData);
      } else if (mod && name === 'bookshelfDetail') {
        sceneState = mod.buildDetailScene(getModuleHelpers(), sceneData);
      } else if (mod && name === 'readingDesk') {
        sceneState = mod.buildReadingDeskScene(getModuleHelpers(), sceneData);
      } else if (mod && name === 'dnfCinematic') {
        sceneState = mod.buildDnfCinematicScene(getModuleHelpers(), sceneData);
      } else if (readMod && name === 'hybridReader') {
        sceneState = readMod.buildHybridReaderScene(getModuleHelpers(), sceneData);
      } else if (readMod && name === 'readAloud') {
        sceneState = readMod.buildReadAloudScene(getModuleHelpers(), sceneData);
      } else if (readMod && name === 'journalDesk') {
        sceneState = readMod.buildJournalDeskScene(getModuleHelpers(), sceneData);
      } else if (analyticsMod && typeof analyticsMod.buildScene === 'function' && analyticsMod.supports(name)) {
        sceneState = analyticsMod.buildScene(name, getModuleHelpers(), sceneData);
      } else if (profileMod && typeof profileMod.buildScene === 'function' && profileMod.supports(name)) {
        sceneState = profileMod.buildScene(name, getModuleHelpers(), sceneData);
      }
      isPaused = false;
      clock.start();
      if (!rafId) animateLoop();
      notifyHost('ready', { scene: name });
      return true;
    },
    command: function (method, payload) {
      payload = payload || {};
      if (method === 'setQuality') {
        reducedMotion = !!payload.reducedMotion;
        minFrameIntervalMs = (payload.targetFps && payload.targetFps < 60)
          ? (1000 / Math.max(15, payload.targetFps))
          : 0;
        if (renderer) {
          renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, payload.pixelRatioCap || 1.5));
          renderer.shadowMap.enabled = payload.shadows !== false;
          renderer.shadowMap.needsUpdate = true;
        }
        if (sunLight) {
          sunLight.castShadow = payload.shadows !== false;
        }
        if (renderer && scene && camera) {
          renderer.render(scene, camera);
        }
        return true;
      }
      if (method === 'setSceneData') {
        clearCurrentScene();
        setupLights(!!payload.isDark);
        var mod = window.Booklynn3DBookshelfModule;
        var readMod = window.Booklynn3DReadingModule;
        var analyticsMod = window.Booklynn3DAnalyticsModule;
        var profileMod = window.Booklynn3DProfileModule;
        if (mod && activeSceneName === 'bookshelfGallery') {
          sceneState = mod.buildGalleryScene(getModuleHelpers(), payload);
        } else if (mod && activeSceneName === 'bookshelfDetail') {
          sceneState = mod.buildDetailScene(getModuleHelpers(), payload);
        } else if (mod && activeSceneName === 'readingDesk') {
          sceneState = mod.buildReadingDeskScene(getModuleHelpers(), payload);
        } else if (mod && activeSceneName === 'dnfCinematic') {
          sceneState = mod.buildDnfCinematicScene(getModuleHelpers(), payload);
        } else if (readMod && activeSceneName === 'hybridReader') {
          sceneState = readMod.buildHybridReaderScene(getModuleHelpers(), payload);
        } else if (readMod && activeSceneName === 'readAloud') {
          sceneState = readMod.buildReadAloudScene(getModuleHelpers(), payload);
        } else if (readMod && activeSceneName === 'journalDesk') {
          sceneState = readMod.buildJournalDeskScene(getModuleHelpers(), payload);
        } else if (analyticsMod && typeof analyticsMod.buildScene === 'function' && analyticsMod.supports(activeSceneName)) {
          sceneState = analyticsMod.buildScene(activeSceneName, getModuleHelpers(), payload);
        } else if (profileMod && typeof profileMod.buildScene === 'function' && profileMod.supports(activeSceneName)) {
          sceneState = profileMod.buildScene(activeSceneName, getModuleHelpers(), payload);
        }
        return true;
      }
      if (sceneState && typeof sceneState[method] === 'function') {
        if (method === 'rotateInspected') {
          sceneState.rotateInspected(payload.dx || 0, payload.dy || 0, payload.dz || 0);
        } else if (method === 'zoom') {
          sceneState.zoom(payload.scale || 1.0);
        } else if (method === 'setBay') {
          sceneState.setBay(payload.bayIndex || 0);
        } else if (method === 'setFocusIndex') {
          sceneState.setFocusIndex(payload.index || 0);
        } else if (method === 'inspectBook') {
          sceneState.inspectBook(payload.bookId || null);
        } else if (method === 'setStage') {
          sceneState.setStage(payload.stage || 0);
        } else {
          sceneState[method](payload);
        }
        return true;
      }
      return false;
    },
    setStep: function (step) {
      setOnboardingStep(step);
    },
    setBookFront: function (bookId, imageData) {
      if (sceneState.type !== 'collection' || !/^data:image\/png;base64,/.test(imageData)) return;
      var currentScene = sceneState;
      var root = currentScene.groups.find(function (item) { return item.userData.id === bookId; });
      if (!root) return;
      var image = new Image();
      image.onload = function () {
        if (sceneState !== currentScene || !renderer) return;
        var canvas = document.createElement('canvas');
        canvas.width = 384;
        canvas.height = 576;
        var context = canvas.getContext('2d');
        context.fillStyle = '#352944';
        context.fillRect(0, 0, 384, 576);
        var scale = Math.min(384 / image.width, 576 / image.height);
        var w = image.width * scale, h = image.height * scale;
        context.drawImage(image, (384 - w) / 2, (576 - h) / 2, w, h);
        var texture = new THREE.CanvasTexture(canvas);
        texture.colorSpace = THREE.SRGBColorSpace;
        var previous = root.userData.front.map;
        if (previous) {
          previous.dispose();
          trackedTextures = trackedTextures.filter(function (item) { return item !== previous; });
        }
        root.userData.front.map = trackTex(texture);
        root.userData.front.needsUpdate = true;
      };
      image.src = imageData;
    },
    setCollectionPlaying: function (playing) {
      if (sceneState.type === 'collection') sceneState.playing = playing === true;
    },
    scaleBook: function (factor) {
      if (sceneState.type !== 'collection' || sceneState.selected < 0 || !Number.isFinite(factor)) return;
      sceneState.scale = Math.max(0.7, Math.min(1.7, sceneState.scale * factor));
    },
    inspect: function (action) {
      if (sceneState.type !== 'collection') return;
      if (action === 'zoomIn') sceneState.scale = Math.min(1.7, sceneState.scale + 0.2);
      if (action === 'zoomOut') sceneState.scale = Math.max(0.7, sceneState.scale - 0.2);
      if (action === 'roll') sceneState.roll += Math.PI / 2;
      if (action === 'reset') {
        sceneState.pitch = sceneState.yaw = sceneState.roll = 0;
        sceneState.scale = 1;
      }
    },
    drag: function (dx, dy) {
      if (sceneState.type === 'collection' && sceneState.selected >= 0) {
        sceneState.yaw += dx * 0.013;
        sceneState.pitch += dy * 0.013;
        return;
      }

      targetDragYaw = Math.max(-0.32, Math.min(0.32, targetDragYaw - dx * 0.0042));
      targetDragPitch = Math.max(-0.18, Math.min(0.18, targetDragPitch - dy * 0.0042));
    },
    pick: function (normX, normY) {
      if (!camera || interactiveObjects.length === 0) return;
      pointer.x = normX * 2 - 1;
      pointer.y = -(normY * 2 - 1);
      raycaster.setFromCamera(pointer, camera);
      var hits = raycaster.intersectObjects(interactiveObjects, false);
      if (hits.length > 0) {
        var data = hits[0].object.userData || {};
        if (data.pickType === 'collectionBook' && sceneState.type === 'collection') {
          sceneState.selected = sceneState.selected === data.index ? -1 : data.index;
          window.Booklynn3D.inspect('reset');
          notifyHost('pick', { type: 'collectionBook', id: sceneState.selected < 0 ? null : data.id });
        } else if (data.pickType === 'book' && sceneState.type === 'landing') {
          sceneState.selectedIndex = (sceneState.selectedIndex === data.index) ? -1 : data.index;
          notifyHost('pick', {
            type: 'book',
            title: sceneState.selectedIndex === -1 ? null : data.title
          });
        } else if (data.pickType === 'book') {
          notifyHost('pick', {
            type: 'book',
            bookId: data.bookId || null,
            title: data.title || null
          });
        } else if (data.pickType === 'shelf') {
          notifyHost('pick', {
            type: 'shelf',
            shelfId: data.shelfId || null,
            index: typeof data.index === 'number' ? data.index : 0,
            name: data.name || null
          });
        } else if (data.pickType === 'notebook') {
          notifyHost('pick', {
            type: 'notebook',
            notebookKey: data.notebookKey || null,
            index: typeof data.index === 'number' ? data.index : 0,
            title: data.title || null
          });
        } else if (data.pickType === 'lamp' && sceneState.type === 'landing') {
          sceneState.warmLamp = !sceneState.warmLamp;
          if (accentLight) {
            accentLight.intensity = sceneState.warmLamp ? 2.6 : 1.0;
          }
          notifyHost('pick', { type: 'lamp', warm: sceneState.warmLamp });
        } else if (data.pickPayload) {
          notifyHost('pick', data.pickPayload);
        }
      }
    },
    pause: function () {
      isPaused = true;
      if (rafId) {
        cancelAnimationFrame(rafId);
        rafId = null;
      }
    },
    resume: function () {
      if (!isPaused || !renderer) return;
      isPaused = false;
      clock.getDelta();
      if (!rafId) animateLoop();
    },
    dispose: function () {
      isPaused = true;
      if (rafId) {
        cancelAnimationFrame(rafId);
        rafId = null;
      }
      window.removeEventListener('resize', resizeRenderer);
      clearCurrentScene();
      if (renderer) {
        try { renderer.dispose(); } catch (_) {}
        renderer = null;
      }
      scene = null;
      camera = null;
      activeSceneName = '';
    }
  };

  notifyHost('booted', {});
})();
