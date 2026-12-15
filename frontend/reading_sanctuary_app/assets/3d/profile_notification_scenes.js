(function () {
  'use strict';

  var SUPPORTED_SCENES = {
    profileSanctuary: true,
    correspondenceDesk: true
  };

  function parseColor(hex, fallback) {
    try {
      return new THREE.Color(hex || fallback || '#6C5CE7');
    } catch (_) {
      return new THREE.Color(fallback || '#6C5CE7');
    }
  }

  function makeNameplateTexture(nameText, subtitleText, isDark) {
    var canvas = document.createElement('canvas');
    canvas.width = 512;
    canvas.height = 128;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = isDark ? '#2B2044' : '#3C276B';
    ctx.fillRect(0, 0, 512, 128);
    ctx.strokeStyle = '#FFD166';
    ctx.lineWidth = 5;
    ctx.strokeRect(10, 10, 492, 108);
    ctx.fillStyle = '#FFF8EE';
    ctx.font = 'bold 34px Georgia, serif';
    ctx.textAlign = 'center';
    ctx.fillText(String(nameText || 'Reader').slice(0, 22), 256, 58);
    ctx.fillStyle = '#FFD166';
    ctx.font = 'bold 20px sans-serif';
    ctx.fillText(String(subtitleText || 'Book Lover').slice(0, 28), 256, 94);
    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return tex;
  }

  function makePortraitTexture(avatarBase64, initials, isDark) {
    var canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 320;
    var ctx = canvas.getContext('2d');
    var bgGrad = ctx.createLinearGradient(0, 0, 256, 320);
    bgGrad.addColorStop(0, isDark ? '#4B397A' : '#EDE4FC');
    bgGrad.addColorStop(1, isDark ? '#2D2150' : '#D5C5F4');
    ctx.fillStyle = bgGrad;
    ctx.fillRect(0, 0, 256, 320);

    // Ornate sanctuary monogram emblem
    ctx.beginPath();
    ctx.arc(128, 146, 72, 0, Math.PI * 2);
    ctx.fillStyle = isDark ? '#6C5CE7' : '#5D429E';
    ctx.fill();
    ctx.lineWidth = 4;
    ctx.strokeStyle = '#FFD166';
    ctx.stroke();

    ctx.fillStyle = '#FFFFFF';
    ctx.font = 'bold 58px Georgia, serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText((initials || 'B').slice(0, 2).toUpperCase(), 128, 150);

    ctx.fillStyle = isDark ? '#E4DCF7' : '#3E2771';
    ctx.font = '600 18px sans-serif';
    ctx.fillText('PERSONAL STUDY', 128, 266);

    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;

    if (avatarBase64 && typeof avatarBase64 === 'string' && avatarBase64.length > 16) {
      var img = new Image();
      img.onload = function () {
        try {
          ctx.clearRect(0, 0, 256, 320);
          var scale = Math.max(256 / img.width, 320 / img.height);
          var w = img.width * scale;
          var h = img.height * scale;
          ctx.drawImage(img, (256 - w) * 0.5, (320 - h) * 0.5, w, h);
          tex.needsUpdate = true;
        } catch (_) {}
      };
      img.src = avatarBase64.indexOf('data:') === 0
        ? avatarBase64
        : ('data:image/png;base64,' + avatarBase64);
    }

    return tex;
  }

  function makeSealTexture(labelText, sealHex, paperHex) {
    var canvas = document.createElement('canvas');
    canvas.width = 320;
    canvas.height = 200;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = paperHex || '#FAF3E6';
    ctx.fillRect(0, 0, 320, 200);
    ctx.strokeStyle = '#D9CBB8';
    ctx.lineWidth = 3;
    ctx.strokeRect(8, 8, 304, 184);

    // Envelope flap crease
    ctx.beginPath();
    ctx.moveTo(12, 12);
    ctx.lineTo(160, 108);
    ctx.lineTo(308, 12);
    ctx.strokeStyle = '#C9B89F';
    ctx.lineWidth = 2;
    ctx.stroke();

    // Wax seal
    ctx.beginPath();
    ctx.arc(160, 106, 22, 0, Math.PI * 2);
    ctx.fillStyle = sealHex || '#B33951';
    ctx.fill();
    ctx.strokeStyle = '#FFD166';
    ctx.lineWidth = 2;
    ctx.stroke();

    ctx.fillStyle = '#3B2C4A';
    ctx.font = 'bold 18px Georgia, serif';
    ctx.textAlign = 'center';
    ctx.fillText(String(labelText || 'Correspondence').slice(0, 24), 160, 166);

    var tex = new THREE.CanvasTexture(canvas);
    tex.colorSpace = THREE.SRGBColorSpace;
    return tex;
  }

  function registerPickable(helpers, object3d, payload) {
    object3d.userData.pickPayload = payload;
    helpers.interactiveObjects.push(object3d);
  }

  function applyProfileLighting(helpers, lightingPreset, studyTheme, isDark) {
    var bgHex = isDark ? '#181228' : '#F3ECFA';
    if (studyTheme === 'darkWalnut') bgHex = isDark ? '#14101B' : '#EFE7DE';
    else if (studyTheme === 'minimalStudio') bgHex = isDark ? '#16171E' : '#F4F4F7';
    helpers.scene.background = new THREE.Color(bgHex);

    if (helpers.lights && helpers.lights.sunLight && helpers.lights.accentLight) {
      var sun = helpers.lights.sunLight;
      var accent = helpers.lights.accentLight;
      if (lightingPreset === 'daylight') {
        sun.intensity = isDark ? 1.05 : 1.45;
        sun.color.setHex(0xfffaf0);
        accent.intensity = 0.85;
      } else if (lightingPreset === 'evening') {
        sun.intensity = 0.65;
        sun.color.setHex(0xffe0b2);
        accent.intensity = 2.5;
        accent.color.setHex(0xffb76b);
      } else if (lightingPreset === 'studio') {
        sun.intensity = 1.25;
        sun.color.setHex(0xffffff);
        accent.intensity = 1.0;
        accent.color.setHex(0xded5f8);
      } else {
        // warmLamp default
        sun.intensity = isDark ? 0.95 : 1.25;
        sun.color.setHex(0xfff3e0);
        accent.intensity = 2.0;
        accent.color.setHex(0xffc978);
      }
    }
  }

  function setProfileCameraPreset(helpers, preset) {
    if (preset === 'desk') {
      helpers.camTargetPos.set(-0.25, 0.92, 2.25);
      helpers.lookTarget.set(-0.22, 0.22, 0.05);
    } else if (preset === 'shelf') {
      helpers.camTargetPos.set(1.25, 0.98, 2.35);
      helpers.lookTarget.set(1.05, 0.45, -0.35);
    } else if (preset === 'trophies') {
      helpers.camTargetPos.set(0.05, 1.08, 2.15);
      helpers.lookTarget.set(0.05, 0.56, -0.45);
    } else {
      helpers.camTargetPos.set(0.15, 1.18, 3.35);
      helpers.lookTarget.set(0.10, 0.28, -0.10);
    }
  }

  function buildProfileSanctuaryScene(helpers, data) {
    data = data || {};
    var isDark = !!data.isDark;
    var lightingPreset = data.lightingPreset || 'warmLamp';
    var studyTheme = data.studyTheme || 'oakStudy';
    var cameraPreset = data.cameraPreset || 'overview';
    var displayName = data.displayName || 'Booklynn Reader';
    var rankLabel = data.rankLabel || 'Book Lover';
    var initials = (displayName.trim().slice(0, 2) || 'BL').toUpperCase();
    var avatarBase64 = data.avatarBase64 || null;
    var books = Array.isArray(data.books) ? data.books.slice(0, 6) : [];
    var completedBooks = Number(data.completedBooks || 0);
    var streakDays = Number(data.currentStreakDays || 0);

    applyProfileLighting(helpers, lightingPreset, studyTheme, isDark);
    setProfileCameraPreset(helpers, cameraPreset);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    var woodBase = '#B4845E';
    var woodGrain = '#9A6C48';
    if (studyTheme === 'darkWalnut') {
      woodBase = '#6B4634';
      woodGrain = '#4E3123';
    } else if (studyTheme === 'lavenderSanctuary') {
      woodBase = '#A690CE';
      woodGrain = '#8D76B8';
    } else if (studyTheme === 'minimalStudio') {
      woodBase = isDark ? '#3B3F4C' : '#DDD6CC';
      woodGrain = isDark ? '#2D303A' : '#C8C0B4';
    }

    var woodTex = helpers.makeWoodTexture(woodBase, woodGrain);
    var woodMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      map: woodTex,
      roughness: 0.72,
      metalness: 0.04
    }));
    var brassMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: 0xffd166,
      roughness: 0.28,
      metalness: 0.85
    }));
    var floorMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x201936 : 0xe9dff7,
      roughness: 0.90,
      metalness: 0.02
    }));

    // Study floor
    var floor = new THREE.Mesh(helpers.trackGeo(new THREE.PlaneGeometry(16, 12)), floorMat);
    floor.rotation.x = -Math.PI * 0.5;
    floor.position.set(0, -0.78, 0);
    floor.receiveShadow = true;
    helpers.scene.add(floor);

    // Reading desk surface & legs
    var deskTop = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(2.35, 0.08, 1.05)), woodMat);
    deskTop.position.set(-0.22, -0.02, 0.12);
    deskTop.castShadow = true;
    deskTop.receiveShadow = true;
    helpers.scene.add(deskTop);

    [-1.25, 0.82].forEach(function (lx) {
      [-0.28, 0.52].forEach(function (lz) {
        var leg = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.08, 0.74, 0.08)), woodMat);
        leg.position.set(lx, -0.41, lz);
        leg.castShadow = true;
        helpers.scene.add(leg);
      });
    });

    // Warm desk blotter pad
    var blotterMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x2f254a : 0xf7f0e3,
      roughness: 0.85
    }));
    var blotter = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.95, 0.014, 0.58)), blotterMat);
    blotter.position.set(-0.22, 0.028, 0.18);
    blotter.receiveShadow = true;
    helpers.scene.add(blotter);

    // Framed Portrait on desk left-center (tap -> edit profile)
    var portraitGroup = new THREE.Group();
    portraitGroup.position.set(-0.88, 0.31, -0.06);
    portraitGroup.rotation.y = 0.24;
    var frameOuter = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.46, 0.56, 0.04)), brassMat);
    frameOuter.castShadow = true;
    portraitGroup.add(frameOuter);
    var portraitTex = helpers.trackTex(makePortraitTexture(avatarBase64, initials, isDark));
    var portraitFace = new THREE.Mesh(
      helpers.trackGeo(new THREE.PlaneGeometry(0.38, 0.48)),
      helpers.trackMat(new THREE.MeshStandardMaterial({ map: portraitTex, roughness: 0.45 }))
    );
    portraitFace.position.z = 0.022;
    portraitGroup.add(portraitFace);
    helpers.scene.add(portraitGroup);
    registerPickable(helpers, frameOuter, { type: 'portrait' });
    registerPickable(helpers, portraitFace, { type: 'portrait' });

    // Desk Nameplate Plaque (tap -> edit profile)
    var plateBase = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.62, 0.14, 0.08)), brassMat);
    plateBase.position.set(-0.22, 0.095, 0.42);
    plateBase.rotation.x = -0.25;
    plateBase.castShadow = true;
    helpers.scene.add(plateBase);
    var plateTex = helpers.trackTex(makeNameplateTexture(displayName, rankLabel, isDark));
    var plateFace = new THREE.Mesh(
      helpers.trackGeo(new THREE.PlaneGeometry(0.58, 0.12)),
      helpers.trackMat(new THREE.MeshStandardMaterial({ map: plateTex, roughness: 0.35 }))
    );
    plateFace.position.set(-0.22, 0.095, 0.462);
    plateFace.rotation.x = -0.25;
    helpers.scene.add(plateFace);
    registerPickable(helpers, plateFace, { type: 'portrait' });
    registerPickable(helpers, plateBase, { type: 'portrait' });

    // Desk Reading Journal (tap -> /journal)
    var journalGroup = helpers.buildPhysicalBook({
      width: 0.34,
      height: 0.46,
      thickness: 0.055,
      coverColor: '#6C5CE7',
      foilColor: '#FFD166'
    });
    journalGroup.root.rotation.set(-Math.PI * 0.5, 0, -0.18);
    journalGroup.root.position.set(-0.34, 0.062, 0.12);
    helpers.scene.add(journalGroup.root);
    journalGroup.root.traverse(function (node) {
      if (node.isMesh) {
        registerPickable(helpers, node, { type: 'journal', route: '/journal' });
      }
    });

    // Desk Warm Brass Lamp (tap -> toggle lighting intensity)
    var lampGroup = new THREE.Group();
    lampGroup.position.set(0.46, 0.02, -0.18);
    var lampBase = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.11, 0.13, 0.05, 16)), brassMat);
    lampGroup.add(lampBase);
    var lampStem = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.02, 0.025, 0.42, 12)), brassMat);
    lampStem.position.y = 0.22;
    lampGroup.add(lampStem);
    var shadeMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: 0xffe4b8,
      emissive: 0xffb347,
      emissiveIntensity: lightingPreset === 'daylight' ? 0.15 : 0.65,
      roughness: 0.55
    }));
    var shade = new THREE.Mesh(helpers.trackGeo(new THREE.ConeGeometry(0.18, 0.20, 18, 1, true)), shadeMat);
    shade.position.y = 0.44;
    lampGroup.add(shade);
    helpers.scene.add(lampGroup);
    registerPickable(helpers, shade, { type: 'lamp' });
    registerPickable(helpers, lampBase, { type: 'lamp' });

    // Achievement Milestone Pedestal & Trophies behind desk (tap -> /statistics)
    var trophyPedestal = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.88, 0.48, 0.34)), woodMat);
    trophyPedestal.position.set(0.04, -0.54 + 0.24, -0.56);
    trophyPedestal.castShadow = true;
    trophyPedestal.receiveShadow = true;
    helpers.scene.add(trophyPedestal);

    // Completed Books Milestone Cup
    var cupColor = completedBooks >= 10 ? 0xffd166 : (completedBooks >= 5 ? 0xd9e0ea : 0xc7926b);
    var cupMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: cupColor,
      roughness: 0.25,
      metalness: 0.85
    }));
    var trophyGroup = new THREE.Group();
    trophyGroup.position.set(-0.14, 0.14, -0.56);
    var cupPedestal = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.14, 0.06, 0.14)), brassMat);
    var cupBowl = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.09, 0.04, 0.18, 16)), cupMat);
    cupBowl.position.y = 0.12;
    trophyGroup.add(cupPedestal);
    trophyGroup.add(cupBowl);
    helpers.scene.add(trophyGroup);
    registerPickable(helpers, cupBowl, { type: 'trophy', title: 'Reading Milestones', route: '/statistics' });
    registerPickable(helpers, cupPedestal, { type: 'trophy', title: 'Reading Milestones', route: '/statistics' });

    // Streak Ring Orb (lit brighter when streakDays > 0)
    var streakGroup = new THREE.Group();
    streakGroup.position.set(0.24, 0.25, -0.56);
    var ringMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: streakDays > 0 ? 0xff9e7d : 0x9c8cb8,
      emissive: streakDays > 0 ? 0xff7043 : 0x000000,
      emissiveIntensity: streakDays > 0 ? 0.42 : 0,
      roughness: 0.28,
      metalness: 0.72
    }));
    var streakRing = new THREE.Mesh(helpers.trackGeo(new THREE.TorusGeometry(0.11, 0.025, 14, 28)), ringMat);
    streakGroup.add(streakRing);
    helpers.scene.add(streakGroup);
    registerPickable(helpers, streakRing, { type: 'streak', title: 'Reading Streak & Goals', route: '/statistics/goals' });

    // Personal Featured Bookshelf (right side of study, reusing buildRichBookMesh)
    var shelfGroup = new THREE.Group();
    shelfGroup.position.set(1.28, 0.12, -0.25);
    shelfGroup.rotation.y = -0.34;
    var shelfBack = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(1.16, 1.18, 0.05)), woodMat);
    shelfBack.position.set(0, 0.15, -0.15);
    shelfBack.castShadow = true;
    shelfGroup.add(shelfBack);

    [-0.36, 0.14, 0.64].forEach(function (sy) {
      var plank = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(1.18, 0.04, 0.30)), woodMat);
      plank.position.set(0, sy, 0);
      plank.castShadow = true;
      plank.receiveShadow = true;
      shelfGroup.add(plank);
    });
    [-0.56, 0.56].forEach(function (sx) {
      var side = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.05, 1.18, 0.30)), woodMat);
      side.position.set(sx, 0.15, 0);
      side.castShadow = true;
      shelfGroup.add(side);
    });

    var mod = window.Booklynn3DBookshelfModule;
    var bookX = -0.40;
    for (var i = 0; i < books.length; i++) {
      var spec = books[i] || {};
      var bh = Math.max(0.24, Math.min(0.38, spec.heightM || 0.32));
      var bt = Math.max(0.032, Math.min(0.075, spec.thicknessM || 0.045));
      var bd = Math.max(0.16, Math.min(0.24, spec.widthM || 0.21));
      var mesh;
      if (mod && typeof mod.buildRichBookMesh === 'function') {
        mesh = mod.buildRichBookMesh(helpers, {
          title: spec.title || 'Book',
          author: spec.author || '',
          coverColor: spec.frontColorHex || '#6C5CE7',
          spineColor: spec.spineColorHex || spec.frontColorHex || '#6C5CE7',
          foilColor: spec.foilColorHex || '#FFD166',
          spineDarkText: !!spec.spineDarkText,
          height: bh,
          thickness: bt,
          depth: bd
        });
      } else {
        mesh = new THREE.Mesh(
          helpers.trackGeo(new THREE.BoxGeometry(bt, bh, bd)),
          helpers.trackMat(new THREE.MeshStandardMaterial({ color: parseColor(spec.frontColorHex, '#6C5CE7') }))
        );
      }
      mesh.position.set(bookX + bt * 0.5, 0.16 + bh * 0.5, 0.01);
      mesh.castShadow = true;
      shelfGroup.add(mesh);
      registerPickable(helpers, mesh, {
        type: 'book',
        bookId: spec.bookId || '',
        title: spec.title || 'Book',
        route: spec.bookId ? ('/book/' + spec.bookId) : null
      });
      bookX += bt + 0.03;
      if (bookX > 0.42) break;
    }

    if (books.length === 0) {
      // Tidy brass bookend when featured shelf is empty (never fake books)
      var bookend = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.12, 0.22, 0.16)), brassMat);
      bookend.position.set(-0.42, 0.27, 0);
      shelfGroup.add(bookend);
      registerPickable(helpers, bookend, { type: 'shelf', route: '/bookshelves' });
    }

    helpers.scene.add(shelfGroup);

    var warmLamp = lightingPreset !== 'daylight';
    return {
      type: 'profileSanctuary',
      supportsIdleSleep: true,
      elapsed: 0,
      setCameraPreset: function (payload) {
        setProfileCameraPreset(helpers, (payload && payload.preset) || 'overview');
      },
      resetCamera: function () {
        setProfileCameraPreset(helpers, 'overview');
      },
      toggleLamp: function () {
        warmLamp = !warmLamp;
        shadeMat.emissiveIntensity = warmLamp ? 0.65 : 0.12;
        if (helpers.lights && helpers.lights.accentLight) {
          helpers.lights.accentLight.intensity = warmLamp ? 2.2 : 0.8;
        }
      },
      isActiveMotion: function () {
        return streakDays > 0;
      },
      update: function (dt, t, reducedMotion) {
        if (!reducedMotion && streakDays > 0) {
          streakRing.rotation.y = t * 0.65;
          streakGroup.position.y = 0.25 + Math.sin(t * 1.5) * 0.025;
        }
      }
    };
  }

  function buildCorrespondenceDeskScene(helpers, data) {
    data = data || {};
    var isDark = !!data.isDark;
    var items = Array.isArray(data.items) ? data.items.slice(0, 7) : [];
    var selectedId = data.selectedId || null;

    helpers.scene.background = new THREE.Color(isDark ? 0x171226 : 0xf4effb);
    helpers.camTargetPos.set(0, 1.38, 2.35);
    helpers.lookTarget.set(0, 0.06, 0.04);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    var woodTex = helpers.makeWoodTexture(isDark ? '#583A2C' : '#A97A57', isDark ? '#3F271C' : '#8C6242');
    var deskMat = helpers.trackMat(new THREE.MeshStandardMaterial({ map: woodTex, roughness: 0.72 }));
    var blotterMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x2d2348 : 0xf9f3e7,
      roughness: 0.88
    }));
    var brassMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: 0xffd166,
      roughness: 0.26,
      metalness: 0.86
    }));

    var floor = new THREE.Mesh(
      helpers.trackGeo(new THREE.PlaneGeometry(14, 10)),
      helpers.trackMat(new THREE.MeshStandardMaterial({ color: isDark ? 0x1d1632 : 0xe9dff7, roughness: 0.92 }))
    );
    floor.rotation.x = -Math.PI * 0.5;
    floor.position.y = -0.80;
    floor.receiveShadow = true;
    helpers.scene.add(floor);

    var desk = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(2.6, 0.09, 1.35)), deskMat);
    desk.position.set(0, -0.05, 0);
    desk.castShadow = true;
    desk.receiveShadow = true;
    helpers.scene.add(desk);

    var blotter = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(1.95, 0.014, 0.95)), blotterMat);
    blotter.position.set(0, 0.002, 0.04);
    blotter.receiveShadow = true;
    helpers.scene.add(blotter);

    // Brass tray backing & inkwell stationery accents
    var tray = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(1.75, 0.022, 0.24)), deskMat);
    tray.position.set(0, 0.02, -0.34);
    tray.receiveShadow = true;
    helpers.scene.add(tray);

    var inkwell = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.065, 0.075, 0.09, 16)), brassMat);
    inkwell.position.set(-0.96, 0.055, -0.28);
    inkwell.castShadow = true;
    helpers.scene.add(inkwell);

    var envelopes = [];
    var sealColors = {
      reading: '#5D429E',
      milestones: '#D49A2A',
      reviews: '#E07142',
      tbr: '#4A7C7E',
      reports: '#7B6AEF',
      updates: '#B33951'
    };

    var count = items.length;
    var startX = count > 1 ? -Math.min(0.75, (count - 1) * 0.13) : 0;
    var stepX = count > 1 ? (Math.abs(startX) * 2) / (count - 1) : 0;

    for (var i = 0; i < count; i++) {
      var item = items[i] || {};
      var cat = String(item.category || 'reading').toLowerCase();
      var sealHex = sealColors[cat] || '#6C5CE7';
      var isMilestone = cat === 'milestones';
      var isRead = !!item.read;
      var isSelected = selectedId && selectedId === item.id;

      var group = new THREE.Group();
      var baseX = startX + i * stepX;
      var baseY = isMilestone ? 0.09 : 0.045;
      var baseZ = (i % 2 === 0 ? -0.10 : 0.16);
      group.position.set(baseX, baseY + (isSelected ? 0.24 : 0), baseZ + (isSelected ? 0.26 : 0));

      if (isMilestone) {
        // Rolled milestone certificate with gold ribbon band
        var scrollMat = helpers.trackMat(new THREE.MeshStandardMaterial({
          color: isRead ? 0xf2eadf : 0xfff8eb,
          roughness: 0.72
        }));
        var scrollMesh = new THREE.Mesh(
          helpers.trackGeo(new THREE.CylinderGeometry(0.055, 0.055, 0.44, 18)),
          scrollMat
        );
        scrollMesh.rotation.z = Math.PI * 0.5;
        scrollMesh.rotation.y = 0.25;
        scrollMesh.castShadow = true;
        group.add(scrollMesh);

        var ribbon = new THREE.Mesh(
          helpers.trackGeo(new THREE.CylinderGeometry(0.059, 0.059, 0.05, 18)),
          brassMat
        );
        ribbon.rotation.z = Math.PI * 0.5;
        ribbon.rotation.y = 0.25;
        group.add(ribbon);
      } else {
        // Tactile correspondence envelope
        var envTex = helpers.trackTex(makeSealTexture(item.title || 'Letter', sealHex, isRead ? '#EDE6DA' : '#FCF7EE'));
        var envMat = helpers.trackMat(new THREE.MeshStandardMaterial({
          map: envTex,
          roughness: isRead ? 0.85 : 0.68
        }));
        var envMesh = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.36, 0.018, 0.24)), envMat);
        envMesh.castShadow = true;
        envMesh.receiveShadow = true;
        envMesh.rotation.y = ((i - count * 0.5) * 0.08);
        group.add(envMesh);
      }

      helpers.scene.add(group);
      group.traverse(function (n) {
        if (n.isMesh) {
          registerPickable(helpers, n, {
            type: 'notification',
            notificationId: item.id || ''
          });
        }
      });

      envelopes.push({
        id: item.id || '',
        group: group,
        baseX: baseX,
        baseY: baseY,
        baseZ: baseZ,
        unread: !isRead
      });
    }

    return {
      type: 'correspondenceDesk',
      supportsIdleSleep: true,
      elapsed: 0,
      selectedId: selectedId,
      openEnvelope: function (payload) {
        this.selectedId = (payload && payload.notificationId) || null;
      },
      closeEnvelope: function () {
        this.selectedId = null;
      },
      resetCamera: function () {
        helpers.camTargetPos.set(0, 1.38, 2.35);
        helpers.lookTarget.set(0, 0.06, 0.04);
      },
      isActiveMotion: function () {
        return envelopes.some(function (e) { return e.unread; }) || !!this.selectedId;
      },
      update: function (dt, t, reducedMotion) {
        var selId = this.selectedId;
        for (var k = 0; k < envelopes.length; k++) {
          var env = envelopes[k];
          var isSel = selId && env.id === selId;
          var targetY = env.baseY + (isSel ? 0.26 : (env.unread && !reducedMotion ? Math.sin(t * 2.0 + k) * 0.012 : 0));
          var targetZ = env.baseZ + (isSel ? 0.28 : 0);
          var alpha = reducedMotion ? 1.0 : Math.min(1.0, dt * 8.0);
          env.group.position.y += (targetY - env.group.position.y) * alpha;
          env.group.position.z += (targetZ - env.group.position.z) * alpha;
          var targetRotX = isSel ? -0.35 : 0;
          env.group.rotation.x += (targetRotX - env.group.rotation.x) * alpha;
        }
      }
    };
  }

  window.Booklynn3DProfileModule = {
    supports: function (name) {
      return !!SUPPORTED_SCENES[name];
    },
    buildScene: function (name, helpers, sceneData) {
      if (name === 'profileSanctuary') {
        return buildProfileSanctuaryScene(helpers, sceneData);
      }
      if (name === 'correspondenceDesk') {
        return buildCorrespondenceDeskScene(helpers, sceneData);
      }
      return {};
    }
  };
})();
