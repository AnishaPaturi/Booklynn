(function () {
  'use strict';

  var SUPPORTED_SCENES = {
    analyticsMuseum: true,
    goalsGallery: true,
    yearlyWrapUp: true,
    calendarSculpture: true,
    activityObservatory: true,
    dailyClock: true,
    weeklyTowers: true,
    annualHeatmap: true
  };

  function parseColor(hex, fallback) {
    try {
      return new THREE.Color(hex || fallback || '#6C5CE7');
    } catch (_) {
      return new THREE.Color(fallback || '#6C5CE7');
    }
  }

  function makePedestal(helpers, width, height, depth, colorHex, x, y, z) {
    var mat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: parseColor(colorHex, '#E8DFD1'),
      roughness: 0.72,
      metalness: 0.05
    }));
    var mesh = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(width, height, depth)), mat);
    mesh.position.set(x, y, z);
    mesh.castShadow = true;
    mesh.receiveShadow = true;
    helpers.scene.add(mesh);
    return mesh;
  }

  function addMuseumFloor(helpers, isDark) {
    helpers.scene.background = new THREE.Color(isDark ? 0x171226 : 0xf4effb);
    var floorMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: isDark ? 0x201938 : 0xebe1f8,
      roughness: 0.90,
      metalness: 0.04
    }));
    var floor = new THREE.Mesh(helpers.trackGeo(new THREE.PlaneGeometry(36, 26)), floorMat);
    floor.rotation.x = -Math.PI * 0.5;
    floor.position.set(0, -0.78, 0);
    floor.receiveShadow = true;
    helpers.scene.add(floor);
  }

  function buildBookStack(helpers, books, baseX, baseY, baseZ, maxBooks) {
    var specs = Array.isArray(books) ? books.slice(0, maxBooks || 12) : [];
    var mod = window.Booklynn3DBookshelfModule;
    var meshes = [];
    var curY = baseY;
    for (var i = 0; i < specs.length; i++) {
      var spec = specs[i] || {};
      var w = spec.widthM || 0.16;
      var h = spec.heightM || 0.24;
      var t = Math.max(0.020, Math.min(0.055, spec.thicknessM || 0.030));
      var colHex = spec.frontColorHex || spec.spineColorHex || (i % 2 === 0 ? '#6C5CE7' : '#FF9E7D');
      var bookMesh;
      if (mod && typeof mod.buildRichBookMesh === 'function') {
        bookMesh = mod.buildRichBookMesh(helpers, {
          title: spec.title || 'Book',
          author: spec.author || '',
          frontColor: colHex,
          spineColor: spec.spineColorHex || colHex,
          backColor: spec.backColorHex || colHex,
          foilColor: spec.foilColorHex || '#F3D58D',
          width: w,
          height: h,
          thickness: t
        });
      } else {
        var mat = helpers.trackMat(new THREE.MeshStandardMaterial({
          color: parseColor(colHex, '#6C5CE7'),
          roughness: 0.58
        }));
        bookMesh = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(w, t, h)), mat);
      }
      bookMesh.position.set(baseX + ((i % 3) - 1) * 0.008, curY + t * 0.5, baseZ);
      bookMesh.rotation.set(Math.PI * 0.5, ((i % 5) - 2) * 0.06, 0);
      bookMesh.castShadow = true;
      bookMesh.receiveShadow = true;
      bookMesh.userData = {
        pickPayload: {
          type: 'book',
          bookId: spec.bookId || '',
          title: spec.title || 'Book'
        }
      };
      helpers.scene.add(bookMesh);
      helpers.interactiveObjects.push(bookMesh);
      meshes.push(bookMesh);
      curY += t + 0.003;
    }
    return meshes;
  }

  function makeColumnBars(helpers, items, opts) {
    opts = opts || {};
    var originX = opts.originX || 0;
    var baseY = opts.baseY != null ? opts.baseY : -0.62;
    var originZ = opts.originZ || 0;
    var spacing = opts.spacing || 0.34;
    var maxHeight = opts.maxHeight || 1.65;
    var barWidth = opts.barWidth || 0.22;
    var barDepth = opts.barDepth || 0.22;
    var maxVal = 0;
    for (var i = 0; i < items.length; i++) {
      var v = Math.max(0, Number(items[i].value || 0));
      if (v > maxVal) maxVal = v;
    }
    var scaleRef = maxVal > 0 ? maxVal : 1;
    var count = items.length;
    var startX = originX - ((count - 1) * spacing) * 0.5;
    var columns = [];

    // Zero-baseline oak plinth
    makePedestal(
      helpers,
      Math.max(1.2, count * spacing + 0.45),
      0.10,
      barDepth + 0.46,
      opts.isDark ? '#4B3224' : '#B98A63',
      originX,
      baseY - 0.05,
      originZ
    );

    for (var j = 0; j < count; j++) {
      var item = items[j];
      var val = Math.max(0, Number(item.value || 0));
      var h = val <= 0 ? 0.035 : Math.max(0.08, (val / scaleRef) * maxHeight);
      var colHex = item.color || (j % 2 === 0 ? '#6C5CE7' : '#8BD3C7');
      var mat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: parseColor(colHex, '#6C5CE7'),
        roughness: val > 0 ? 0.48 : 0.85,
        metalness: val > 0 ? 0.08 : 0.0
      }));
      var mesh = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(barWidth, h, barDepth)), mat);
      mesh.position.set(startX + j * spacing, baseY + h * 0.5, originZ);
      mesh.castShadow = true;
      mesh.receiveShadow = true;
      mesh.userData = {
        pickPayload: {
          type: opts.pickType || 'analyticsBar',
          index: j,
          label: item.label || '',
          value: val
        }
      };
      helpers.scene.add(mesh);
      helpers.interactiveObjects.push(mesh);
      columns.push({ mesh: mesh, targetHeight: h, baseY: baseY });
    }
    return columns;
  }

  function applyInspectionCamera(helpers, perspectivePos, perspectiveLook, orthoPos, orthoLook, isOrtho) {
    if (isOrtho) {
      helpers.camera.fov = 22;
      helpers.camera.updateProjectionMatrix();
      helpers.camTargetPos.set(orthoPos[0], orthoPos[1], orthoPos[2]);
      helpers.lookTarget.set(orthoLook[0], orthoLook[1], orthoLook[2]);
    } else {
      helpers.camera.fov = 42;
      helpers.camera.updateProjectionMatrix();
      helpers.camTargetPos.set(perspectivePos[0], perspectivePos[1], perspectivePos[2]);
      helpers.lookTarget.set(perspectiveLook[0], perspectiveLook[1], perspectiveLook[2]);
    }
  }

  function buildAnalyticsMuseumScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);

    var bars = Array.isArray(data.bars) && data.bars.length > 0
      ? data.bars
      : [
          { label: 'Jan', value: 0 }, { label: 'Feb', value: 0 },
          { label: 'Mar', value: 0 }, { label: 'Apr', value: 0 },
          { label: 'May', value: 0 }, { label: 'Jun', value: 0 }
        ];
    makeColumnBars(helpers, bars, {
      originX: -0.35,
      baseY: -0.62,
      originZ: 0.0,
      spacing: Math.min(0.32, 3.2 / Math.max(1, bars.length)),
      barWidth: 0.18,
      barDepth: 0.20,
      maxHeight: 1.55,
      isDark: isDark,
      pickType: 'analyticsBar'
    });

    // Genre & reading-vs-listening pedestal showcase on right wing
    var readMin = Math.max(0, Number(data.readingMinutes || 0));
    var listenMin = Math.max(0, Number(data.listeningMinutes || 0));
    var modRef = Math.max(1, Math.max(readMin, listenMin));
    makePedestal(helpers, 1.15, 0.12, 0.90, isDark ? '#32264B' : '#DDD6FE', 1.65, -0.72, 0.25);
    var rH = Math.max(0.08, (readMin / modRef) * 1.10);
    var lH = Math.max(0.08, (listenMin / modRef) * 1.10);
    var rMesh = new THREE.Mesh(
      helpers.trackGeo(new THREE.CylinderGeometry(0.14, 0.16, rH, 24)),
      helpers.trackMat(new THREE.MeshStandardMaterial({ color: '#6C5CE7', roughness: 0.42 }))
    );
    rMesh.position.set(1.42, -0.66 + rH * 0.5, 0.25);
    rMesh.castShadow = true;
    rMesh.userData = { pickPayload: { type: 'modality', kind: 'reading', value: readMin } };
    helpers.scene.add(rMesh);
    helpers.interactiveObjects.push(rMesh);

    var lMesh = new THREE.Mesh(
      helpers.trackGeo(new THREE.CylinderGeometry(0.14, 0.16, lH, 24)),
      helpers.trackMat(new THREE.MeshStandardMaterial({ color: '#FF9E7D', roughness: 0.42 }))
    );
    lMesh.position.set(1.88, -0.66 + lH * 0.5, 0.25);
    lMesh.castShadow = true;
    lMesh.userData = { pickPayload: { type: 'modality', kind: 'listening', value: listenMin } };
    helpers.scene.add(lMesh);
    helpers.interactiveObjects.push(lMesh);

    // Completed books pedestal on left wing (genuine VirtualBookSpec stack)
    makePedestal(helpers, 0.72, 0.14, 0.72, isDark ? '#4A3125' : '#9C6E49', -1.85, -0.71, 0.22);
    buildBookStack(helpers, data.books || [], -1.85, -0.64, 0.22, 10);

    // Streak golden beacon ring above reading monument
    var streak = Math.max(0, Number(data.streakDays || 0));
    var haloMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: streak > 0 ? '#FFD166' : '#B7AFC9',
      roughness: 0.26,
      metalness: 0.85
    }));
    var halo = new THREE.Mesh(helpers.trackGeo(new THREE.TorusGeometry(0.24, 0.04, 16, 42)), haloMat);
    halo.position.set(1.65, 0.92, 0.25);
    halo.castShadow = true;
    helpers.scene.add(halo);

    var isOrtho = !!data.orthoInspect;
    applyInspectionCamera(helpers, [0.15, 1.35, 4.45], [0, 0.12, 0], [-0.30, 0.15, 7.6], [-0.30, 0.10, 0], isOrtho);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'analyticsMuseum',
      supportsIdleSleep: false,
      setOrthoInspection: function (payload) {
        applyInspectionCamera(helpers, [0.15, 1.35, 4.45], [0, 0.12, 0], [-0.30, 0.15, 7.6], [-0.30, 0.10, 0], !!(payload && payload.enabled));
      },
      resetCamera: function () {
        applyInspectionCamera(helpers, [0.15, 1.35, 4.45], [0, 0.12, 0], [-0.30, 0.15, 7.6], [-0.30, 0.10, 0], false);
      },
      update: function (dt, t, reducedMotion) {
        if (!reducedMotion) {
          halo.rotation.y = t * 0.85;
          halo.position.y = 0.92 + Math.sin(t * 1.4) * 0.04;
        }
      }
    };
  }

  function buildGoalsGalleryScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var goals = Array.isArray(data.goals) ? data.goals : [];
    var rings = [];

    if (goals.length === 0) {
      makePedestal(helpers, 1.8, 0.22, 0.9, isDark ? '#3B2D54' : '#DDD6FE', 0, -0.66, 0);
      var emptyArch = new THREE.Mesh(
        helpers.trackGeo(new THREE.TorusGeometry(0.42, 0.055, 18, 48, Math.PI)),
        helpers.trackMat(new THREE.MeshStandardMaterial({ color: '#6C5CE7', roughness: 0.45 }))
      );
      emptyArch.position.set(0, -0.52, 0);
      helpers.scene.add(emptyArch);
    } else {
      var shown = goals.slice(0, 6);
      var spacing = 1.05;
      var startX = -((shown.length - 1) * spacing) * 0.5;
      for (var i = 0; i < shown.length; i++) {
        var g = shown[i];
        var pct = Math.max(0.0, Math.min(1.0, Number(g.percentage || 0) / 100.0));
        var x = startX + i * spacing;
        var done = !!g.completed;
        makePedestal(helpers, 0.78, 0.24, 0.78, done ? '#FFEAB6' : (isDark ? '#2B2244' : '#EAE1FA'), x, -0.65, 0);

        // Background track ring
        var track = new THREE.Mesh(
          helpers.trackGeo(new THREE.TorusGeometry(0.30, 0.045, 14, 40)),
          helpers.trackMat(new THREE.MeshStandardMaterial({ color: isDark ? '#3F355C' : '#D5C9EE', roughness: 0.65 }))
        );
        track.position.set(x, 0.05, 0);
        helpers.scene.add(track);

        // Progress arc torus
        var arcAngle = Math.max(0.10, pct * Math.PI * 2);
        var arcColor = done ? '#2E9E67' : (g.goalType === 'BOOKS_COMPLETED' ? '#6C5CE7' : '#FF9E7D');
        var arc = new THREE.Mesh(
          helpers.trackGeo(new THREE.TorusGeometry(0.30, 0.058, 16, 48, arcAngle)),
          helpers.trackMat(new THREE.MeshStandardMaterial({
            color: parseColor(arcColor),
            roughness: 0.28,
            metalness: done ? 0.55 : 0.12
          }))
        );
        arc.position.set(x, 0.05, 0.01);
        arc.rotation.z = Math.PI * 0.5;
        arc.castShadow = true;
        arc.userData = {
          pickPayload: { type: 'goal', goalId: g.id || '', index: i }
        };
        helpers.scene.add(arc);
        helpers.interactiveObjects.push(arc);
        rings.push(arc);

        // Slot mini-books at foot of pedestal for book goals
        if (g.goalType === 'BOOKS_COMPLETED') {
          var slots = Math.min(8, Math.max(1, Number(g.currentValue || 0)));
          for (var s = 0; s < slots; s++) {
            var b = new THREE.Mesh(
              helpers.trackGeo(new THREE.BoxGeometry(0.05, 0.22, 0.14)),
              helpers.trackMat(new THREE.MeshStandardMaterial({
                color: s % 2 === 0 ? '#6C5CE7' : '#FF9E7D',
                roughness: 0.55
              }))
            );
            b.position.set(x - 0.24 + s * 0.068, -0.42, 0.26);
            b.castShadow = true;
            helpers.scene.add(b);
          }
        }
      }
    }

    helpers.camTargetPos.set(0, 0.95, 3.85);
    helpers.lookTarget.set(0, -0.08, 0);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'goalsGallery',
      supportsIdleSleep: false,
      resetCamera: function () {
        helpers.camTargetPos.set(0, 0.95, 3.85);
        helpers.lookTarget.set(0, -0.08, 0);
      },
      update: function (dt, t, reducedMotion) {
        if (!reducedMotion) {
          for (var k = 0; k < rings.length; k++) {
            rings[k].position.y = 0.05 + Math.sin(t * 1.5 + k * 0.7) * 0.025;
          }
        }
      }
    };
  }

  function buildYearlyWrapUpScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var stage = Math.max(0, Math.min(11, Number(data.stage || 0)));

    var pedestals = [];
    for (var s = 0; s < 12; s++) {
      var angle = (s / 12) * Math.PI * 2;
      var px = s * 3.8;
      makePedestal(helpers, 1.85, 0.16, 1.35, isDark ? '#2B2246' : '#E7DCF7', px, -0.70, 0);
      if (s === 1 || s === 10) {
        buildBookStack(helpers, data.books || [], px, -0.62, 0, 9);
      } else if (s === 3 && Array.isArray(data.monthlyBars) && data.monthlyBars.length > 0) {
        makeColumnBars(helpers, data.monthlyBars, {
          originX: px,
          baseY: -0.60,
          originZ: 0,
          spacing: 0.14,
          barWidth: 0.10,
          barDepth: 0.12,
          maxHeight: 1.15,
          isDark: isDark
        });
      } else {
        var accent = ['#6C5CE7', '#FF9E7D', '#8BD3C7', '#FFD166'][s % 4];
        var gem = new THREE.Mesh(
          helpers.trackGeo(s % 2 === 0 ? new THREE.OctahedronGeometry(0.32, 0) : new THREE.TorusKnotGeometry(0.22, 0.07, 48, 8)),
          helpers.trackMat(new THREE.MeshStandardMaterial({
            color: parseColor(accent),
            roughness: 0.28,
            metalness: 0.45
          }))
        );
        gem.position.set(px, 0.18, 0);
        gem.castShadow = true;
        helpers.scene.add(gem);
        pedestals.push({ mesh: gem, baseX: px, stageIdx: s });
      }
    }

    function snapStage(idx) {
      var tx = Math.max(0, Math.min(11, idx)) * 3.8;
      helpers.camTargetPos.set(tx, 0.85, 3.25);
      helpers.lookTarget.set(tx, 0.05, 0);
    }
    snapStage(stage);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'yearlyWrapUp',
      supportsIdleSleep: false,
      setStage: function (st) { snapStage(st || 0); },
      resetCamera: function () { snapStage(stage); },
      update: function (dt, t, reducedMotion) {
        if (!reducedMotion) {
          for (var i = 0; i < pedestals.length; i++) {
            pedestals[i].mesh.rotation.y = t * 0.75 + i * 0.3;
            pedestals[i].mesh.position.y = 0.18 + Math.sin(t * 1.4 + i) * 0.04;
          }
        }
      }
    };
  }

  function buildCalendarSculptureScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var days = Array.isArray(data.days) ? data.days : [];
    var weekOffset = Math.max(0, Math.min(6, Number(data.weekOffset || 0)));
    var selectedDayNum = Number(data.selectedDay || -1);

    // Physical wooden calendar slab
    makePedestal(helpers, 3.10, 0.14, 2.45, isDark ? '#4B3224' : '#B98A63', 0, -0.70, 0);
    var tiles = [];
    for (var i = 0; i < days.length; i++) {
      var d = days[i];
      var slot = weekOffset + i;
      var col = slot % 7;
      var row = Math.floor(slot / 7);
      var x = -1.14 + col * 0.38;
      var z = -0.82 + row * 0.36;
      var minutes = Number(d.minutesRead || 0);
      var pages = Number(d.pagesRead || 0);
      var hasRead = !!d.hasRead;
      var isFuture = !!d.isFuture;
      var isSelected = Number(d.day) === selectedDayNum;

      var h = hasRead
        ? Math.min(0.38, 0.08 + (minutes * 0.002) + (pages * 0.002))
        : 0.05;
      var color = d.isStar
        ? '#FFD166'
        : (hasRead ? '#78C7A4' : (isFuture ? (isDark ? '#32294E' : '#F3E8D0') : '#E87A6B'));
      var mat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: parseColor(color),
        roughness: d.isStar ? 0.28 : 0.60,
        metalness: d.isStar ? 0.50 : 0.04,
        emissive: isSelected ? parseColor('#6C5CE7') : new THREE.Color(0x000000),
        emissiveIntensity: isSelected ? 0.35 : 0.0
      }));
      var tile = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.31, h, 0.29)), mat);
      tile.position.set(x, -0.63 + h * 0.5 + (isSelected ? 0.05 : 0), z);
      tile.castShadow = true;
      tile.receiveShadow = true;
      tile.userData = {
        pickPayload: { type: 'calendarDay', day: d.day, index: i }
      };
      helpers.scene.add(tile);
      helpers.interactiveObjects.push(tile);
      tiles.push({ mesh: tile, isStar: !!d.isStar, baseY: tile.position.y });
    }

    var isOrtho = !!data.orthoInspect;
    applyInspectionCamera(helpers, [0.1, 2.35, 2.85], [0, -0.50, 0.05], [0, 4.4, 0.01], [0, -0.60, 0], isOrtho);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'calendarSculpture',
      supportsIdleSleep: false,
      setOrthoInspection: function (payload) {
        applyInspectionCamera(helpers, [0.1, 2.35, 2.85], [0, -0.50, 0.05], [0, 4.4, 0.01], [0, -0.60, 0], !!(payload && payload.enabled));
      },
      resetCamera: function () {
        applyInspectionCamera(helpers, [0.1, 2.35, 2.85], [0, -0.50, 0.05], [0, 4.4, 0.01], [0, -0.60, 0], false);
      },
      update: function (dt, t, reducedMotion) {
        if (!reducedMotion) {
          for (var j = 0; j < tiles.length; j++) {
            if (tiles[j].isStar) {
              tiles[j].mesh.position.y = tiles[j].baseY + Math.sin(t * 2.0) * 0.025;
            }
          }
        }
      }
    };
  }

  function buildDailyClockScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var hours = Array.isArray(data.hours) && data.hours.length === 24
      ? data.hours
      : new Array(24).fill(0).map(function (_, i) { return { hour: i, minutes: 0 }; });

    // 24h wooden & brass observatory dial
    makePedestal(helpers, 2.6, 0.12, 2.6, isDark ? '#2B2246' : '#EFE7FA', 0, -0.71, 0);
    var ring = new THREE.Mesh(
      helpers.trackGeo(new THREE.TorusGeometry(1.06, 0.045, 16, 64)),
      helpers.trackMat(new THREE.MeshStandardMaterial({ color: '#D4A857', roughness: 0.28, metalness: 0.85 }))
    );
    ring.rotation.x = Math.PI * 0.5;
    ring.position.set(0, -0.63, 0);
    helpers.scene.add(ring);

    var maxMin = 1;
    for (var i = 0; i < 24; i++) {
      var m = Number(hours[i].minutes || 0);
      if (m > maxMin) maxMin = m;
    }

    for (var h = 0; h < 24; h++) {
      var theta = (h / 24) * Math.PI * 2 - Math.PI * 0.5;
      var rx = Math.cos(theta) * 0.92;
      var rz = Math.sin(theta) * 0.92;
      var mins = Math.max(0, Number(hours[h].minutes || 0));
      var pillarH = mins > 0 ? Math.max(0.10, (mins / maxMin) * 1.15) : 0.04;
      var mesh = new THREE.Mesh(
        helpers.trackGeo(new THREE.CylinderGeometry(0.06, 0.07, pillarH, 14)),
        helpers.trackMat(new THREE.MeshStandardMaterial({
          color: mins > 0 ? (hours[h].listening ? '#FF9E7D' : '#6C5CE7') : (isDark ? '#3E335C' : '#D5C9EE'),
          roughness: 0.45
        }))
      );
      mesh.position.set(rx, -0.63 + pillarH * 0.5, rz);
      mesh.castShadow = true;
      mesh.userData = { pickPayload: { type: 'clockHour', hour: h, minutes: mins } };
      helpers.scene.add(mesh);
      helpers.interactiveObjects.push(mesh);
    }

    helpers.camTargetPos.set(0.0, 2.15, 2.75);
    helpers.lookTarget.set(0, -0.45, 0);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'dailyClock',
      supportsIdleSleep: false,
      resetCamera: function () {
        helpers.camTargetPos.set(0.0, 2.15, 2.75);
        helpers.lookTarget.set(0, -0.45, 0);
      }
    };
  }

  function buildWeeklyTowersScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var days = Array.isArray(data.days) && data.days.length > 0
      ? data.days
      : [
          { label: 'Mon', value: 0 }, { label: 'Tue', value: 0 },
          { label: 'Wed', value: 0 }, { label: 'Thu', value: 0 },
          { label: 'Fri', value: 0 }, { label: 'Sat', value: 0 },
          { label: 'Sun', value: 0 }
        ];
    makeColumnBars(helpers, days, {
      originX: 0,
      baseY: -0.62,
      originZ: 0,
      spacing: 0.42,
      barWidth: 0.25,
      barDepth: 0.25,
      maxHeight: 1.75,
      isDark: isDark,
      pickType: 'weekTower'
    });
    var isOrtho = !!data.orthoInspect;
    applyInspectionCamera(helpers, [0.2, 1.35, 3.85], [0, 0.15, 0], [0, 0.20, 6.8], [0, 0.15, 0], isOrtho);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'weeklyTowers',
      supportsIdleSleep: false,
      setOrthoInspection: function (payload) {
        applyInspectionCamera(helpers, [0.2, 1.35, 3.85], [0, 0.15, 0], [0, 0.20, 6.8], [0, 0.15, 0], !!(payload && payload.enabled));
      },
      resetCamera: function () {
        applyInspectionCamera(helpers, [0.2, 1.35, 3.85], [0, 0.15, 0], [0, 0.20, 6.8], [0, 0.15, 0], false);
      }
    };
  }

  function buildAnnualHeatmapScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var cells = Array.isArray(data.cells) ? data.cells : [];

    // Annual observatory slab (53 weeks x 7 days compact architectural terrain)
    makePedestal(helpers, 4.40, 0.10, 1.15, isDark ? '#32264B' : '#DDD6FE', 0, -0.71, 0);
    var maxIntensity = 1;
    for (var i = 0; i < cells.length; i++) {
      var val = Number(cells[i].minutes || 0) + Number(cells[i].pages || 0);
      if (val > maxIntensity) maxIntensity = val;
    }

    for (var c = 0; c < Math.min(cells.length, 371); c++) {
      var cell = cells[c];
      var weekIdx = Math.floor(c / 7);
      var dayIdx = c % 7;
      var x = -2.02 + weekIdx * 0.077;
      var z = -0.36 + dayIdx * 0.12;
      var raw = Number(cell.minutes || 0) + Number(cell.pages || 0);
      var ratio = raw > 0 ? Math.min(1.0, raw / maxIntensity) : 0;
      var h = raw > 0 ? 0.08 + ratio * 0.38 : 0.025;
      var color = raw === 0
        ? (isDark ? '#2B2244' : '#ECE3F9')
        : (ratio > 0.7 ? '#4D38B2' : (ratio > 0.35 ? '#6C5CE7' : '#A99CF6'));
      var prism = new THREE.Mesh(
        helpers.trackGeo(new THREE.BoxGeometry(0.062, h, 0.095)),
        helpers.trackMat(new THREE.MeshStandardMaterial({ color: parseColor(color), roughness: 0.52 }))
      );
      prism.position.set(x, -0.66 + h * 0.5, z);
      prism.castShadow = raw > 0;
      prism.userData = {
        pickPayload: { type: 'heatmapCell', date: cell.date || '', minutes: cell.minutes || 0, pages: cell.pages || 0 }
      };
      helpers.scene.add(prism);
      if (raw > 0) helpers.interactiveObjects.push(prism);
    }

    var isOrtho = !!data.orthoInspect;
    applyInspectionCamera(helpers, [0, 1.85, 3.15], [0, -0.52, 0], [0, 5.2, 0.01], [0, -0.60, 0], isOrtho);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'annualHeatmap',
      supportsIdleSleep: false,
      setOrthoInspection: function (payload) {
        applyInspectionCamera(helpers, [0, 1.85, 3.15], [0, -0.52, 0], [0, 5.2, 0.01], [0, -0.60, 0], !!(payload && payload.enabled));
      },
      resetCamera: function () {
        applyInspectionCamera(helpers, [0, 1.85, 3.15], [0, -0.52, 0], [0, 5.2, 0.01], [0, -0.60, 0], false);
      }
    };
  }

  function buildActivityObservatoryScene(helpers, data) {
    var isDark = !!data.isDark;
    addMuseumFloor(helpers, isDark);
    var timeline = Array.isArray(data.timeline) && data.timeline.length > 0
      ? data.timeline
      : [
          { label: 'Today', value: 0 },
          { label: 'Week', value: 0 },
          { label: 'Month', value: 0 }
        ];
    makeColumnBars(helpers, timeline, {
      originX: 0,
      baseY: -0.62,
      originZ: 0,
      spacing: Math.min(0.36, 3.4 / Math.max(1, timeline.length)),
      barWidth: 0.20,
      barDepth: 0.20,
      maxHeight: 1.55,
      isDark: isDark,
      pickType: 'activityEvent'
    });
    helpers.camTargetPos.set(0.15, 1.30, 4.10);
    helpers.lookTarget.set(0, 0.08, 0);
    helpers.camCurrentPos.copy(helpers.camTargetPos);
    helpers.lookCurrent.copy(helpers.lookTarget);

    return {
      type: 'activityObservatory',
      supportsIdleSleep: false,
      resetCamera: function () {
        helpers.camTargetPos.set(0.15, 1.30, 4.10);
        helpers.lookTarget.set(0, 0.08, 0);
      }
    };
  }

  window.Booklynn3DAnalyticsModule = {
    supports: function (name) {
      return !!SUPPORTED_SCENES[name];
    },
    buildScene: function (name, helpers, sceneData) {
      switch (name) {
        case 'analyticsMuseum':
          return buildAnalyticsMuseumScene(helpers, sceneData || {});
        case 'goalsGallery':
          return buildGoalsGalleryScene(helpers, sceneData || {});
        case 'yearlyWrapUp':
          return buildYearlyWrapUpScene(helpers, sceneData || {});
        case 'calendarSculpture':
          return buildCalendarSculptureScene(helpers, sceneData || {});
        case 'activityObservatory':
          return buildActivityObservatoryScene(helpers, sceneData || {});
        case 'dailyClock':
          return buildDailyClockScene(helpers, sceneData || {});
        case 'weeklyTowers':
          return buildWeeklyTowersScene(helpers, sceneData || {});
        case 'annualHeatmap':
          return buildAnnualHeatmapScene(helpers, sceneData || {});
        default:
          return { type: name };
      }
    }
  };
})();
