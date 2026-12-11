(function () {
  'use strict';

  function parseCss(hex, fallback) {
    try {
      return new THREE.Color(hex || fallback || '#5E4BCE');
    } catch (_) {
      return new THREE.Color(fallback || '#5E4BCE');
    }
  }

  function applyReadingEnvironmentLights(helpers, env) {
    env = env || {};
    var preset = env.preset || 'cozy_desk';
    var lighting = env.lightingMood || 'warm_evening';
    var intensity = typeof env.lightingIntensity === 'number'
      ? Math.max(0.15, Math.min(1.25, env.lightingIntensity))
      : 0.78;

    var ambientTint = '#FFF5E8';
    var sunTint = '#FFE7C2';
    var accentTint = '#FFBE78';
    var baseAmbient = 0.72;
    var baseSun = 1.45;
    var baseAccent = 0.85;

    if (preset === 'natural_daylight' || lighting === 'daylight') {
      ambientTint = '#F8FBFF';
      sunTint = '#FFFDF5';
      accentTint = '#D7E6FF';
      baseAmbient = 0.92;
      baseSun = 1.72;
      baseAccent = 0.45;
    } else if (preset === 'dark_academia' || lighting === 'dark_env') {
      ambientTint = '#3A2E4A';
      sunTint = '#F2C078';
      accentTint = '#F3A852';
      baseAmbient = 0.36;
      baseSun = 1.05;
      baseAccent = 1.45;
    } else if (preset === 'minimal_studio' || lighting === 'neutral_studio') {
      ambientTint = '#F4EFFA';
      sunTint = '#FFFFFF';
      accentTint = '#B5A3F2';
      baseAmbient = 0.86;
      baseSun = 1.55;
      baseAccent = 0.55;
    } else if (lighting === 'low_light') {
      ambientTint = '#4E4468';
      sunTint = '#FFD9B0';
      accentTint = '#E8A565';
      baseAmbient = 0.44;
      baseSun = 0.95;
      baseAccent = 1.15;
    }

    if (helpers.lights.hemiLight) {
      helpers.lights.hemiLight.color = parseCss(ambientTint, '#FFF5E8');
      helpers.lights.hemiLight.intensity = baseAmbient * (0.45 + 0.65 * intensity);
    }
    if (helpers.lights.sunLight) {
      helpers.lights.sunLight.color = parseCss(sunTint, '#FFE7C2');
      helpers.lights.sunLight.intensity = baseSun * (0.35 + 0.75 * intensity);
    }
    if (helpers.lights.accentLight) {
      helpers.lights.accentLight.color = parseCss(accentTint, '#FFBE78');
      helpers.lights.accentLight.intensity = baseAccent * (0.4 + 0.7 * intensity);
    }
  }

  function buildReadingDeskSurface(helpers, preset) {
    var deskColor = '#735036';
    var trimColor = '#4D3321';
    var matColor = '#2D243C';
    var woodGrain = true;

    if (preset === 'natural_daylight') {
      deskColor = '#D2AF89';
      trimColor = '#A88460';
      matColor = '#EFE9DF';
    } else if (preset === 'dark_academia') {
      deskColor = '#3E271E';
      trimColor = '#24140E';
      matColor = '#1E2C27';
    } else if (preset === 'minimal_studio') {
      deskColor = '#EAE4F5';
      trimColor = '#CFC4E8';
      matColor = '#F8F6FC';
      woodGrain = false;
    }

    var group = new THREE.Group();
    var deskMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: parseCss(deskColor, '#735036'),
      map: woodGrain ? helpers.makeWoodTexture(deskColor, trimColor) : null,
      roughness: woodGrain ? 0.68 : 0.45,
      metalness: 0.04
    }));

    var top = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(5.8, 0.14, 3.6)), deskMat);
    top.position.set(0, -0.58, -0.1);
    top.receiveShadow = true;
    group.add(top);

    var blotterMat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: parseCss(matColor, '#2D243C'),
      roughness: 0.88,
      metalness: 0.02
    }));
    var blotter = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(2.8, 0.018, 1.85)), blotterMat);
    blotter.position.set(0, -0.50, 0.06);
    blotter.receiveShadow = true;
    group.add(blotter);

    if (preset !== 'minimal_studio') {
      var brassMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: 0xD9B56B,
        roughness: 0.30,
        metalness: 0.68
      }));
      var lampBase = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.16, 0.21, 0.05, 20)), brassMat);
      lampBase.position.set(1.65, -0.48, -0.82);
      lampBase.castShadow = true;
      group.add(lampBase);

      var lampStem = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.024, 0.028, 0.92, 12)), brassMat);
      lampStem.position.set(1.65, -0.02, -0.82);
      lampStem.castShadow = true;
      group.add(lampStem);

      var shadeMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: preset === 'dark_academia' ? 0x2F5A45 : 0xF5E7CE,
        emissive: parseCss('#FFB966', '#FFB966'),
        emissiveIntensity: preset === 'natural_daylight' ? 0.1 : 0.35,
        roughness: 0.5
      }));
      var shade = new THREE.Mesh(helpers.trackGeo(new THREE.ConeGeometry(0.28, 0.24, 20, 1, true)), shadeMat);
      shade.position.set(1.42, 0.42, -0.68);
      shade.rotation.z = 0.38;
      group.add(shade);
    }

    helpers.scene.add(group);
    return group;
  }

  function makeCurvedTurningPage(helpers, width, height) {
    var segsX = 14;
    var segsY = 4;
    var geo = helpers.trackGeo(new THREE.PlaneGeometry(width, height, segsX, segsY));
    geo.translate(width * 0.5, 0, 0);

    var basePositions = Float32Array.from(geo.attributes.position.array);
    var texMod = window.Booklynn3DBookshelfModule && window.Booklynn3DBookshelfModule.textures;
    var pageTex = texMod ? texMod.makeEdgeTexture(helpers.trackTex) : null;
    var mat = helpers.trackMat(new THREE.MeshStandardMaterial({
      color: 0xFAF3E3,
      map: pageTex,
      roughness: 0.85,
      side: THREE.DoubleSide
    }));
    var mesh = new THREE.Mesh(geo, mat);
    mesh.visible = false;
    mesh.castShadow = true;

    function applyDeform(progress, forward) {
      var pos = geo.attributes.position;
      var p = Math.max(0, Math.min(1, progress));
      var angle = forward ? -p * Math.PI : -(1 - p) * Math.PI;
      mesh.rotation.y = angle;
      var bendAmt = Math.sin(p * Math.PI) * 0.16;
      for (var i = 0; i < pos.count; i++) {
        var bx = basePositions[i * 3];
        var by = basePositions[i * 3 + 1];
        var u = Math.max(0, Math.min(1, bx / width));
        var arcZ = Math.sin(u * Math.PI) * bendAmt;
        pos.setXYZ(i, bx * (1.0 - bendAmt * 0.25), by, arcZ);
      }
      pos.needsUpdate = true;
      geo.computeVertexNormals();
    }

    return { mesh: mesh, applyDeform: applyDeform };
  }

  window.Booklynn3DReadingModule = {
    buildHybridReaderScene: function (helpers, sceneData) {
      sceneData = sceneData || {};
      var env = sceneData.environment || {};
      var bookSpec = sceneData.book || {};
      var preset = env.preset || 'cozy_desk';
      applyReadingEnvironmentLights(helpers, env);
      buildReadingDeskSurface(helpers, preset);

      var book = helpers.buildPhysicalBook(
        parseCss(bookSpec.frontColor, '#5D48AC'),
        parseCss(bookSpec.foilColor, '#F3D58D'),
        parseCss('#FBF5E8', '#FBF5E8'),
        bookSpec.title || 'Booklynn Book'
      );
      book.root.position.set(0, -0.34, 0.08);
      book.root.rotation.set(-0.82, 0.0, 0.0);
      book.root.scale.setScalar(0.84);
      helpers.scene.add(book.root);

      var turningPage = makeCurvedTurningPage(helpers, 0.56, 1.62);
      turningPage.mesh.position.set(0, 0, 0.06);
      book.root.add(turningPage.mesh);

      var state = {
        mode: env.visualMode || 'hybrid_immersive',
        pageTurnEnabled: env.pageTurnAnimationEnabled !== false,
        openProgress: 0.0,
        targetOpen: 1.0,
        flipping: false,
        flipForward: true,
        flipProgress: 0.0,
        zoomScale: 1.0,
        inspectRot: { x: -0.25, y: -0.45, z: 0.0 },
        idleElapsed: 0.0
      };

      function applyCamera(mode) {
        if (mode === 'book_inspection') {
          helpers.camTargetPos.set(0.0, 0.45, 2.35 / state.zoomScale);
          helpers.lookTarget.set(0.0, 0.05, 0.0);
        } else {
          helpers.camTargetPos.set(0.0, 0.88, 2.08);
          helpers.lookTarget.set(0.0, -0.32, 0.08);
        }
      }

      applyCamera(state.mode);
      helpers.camCurrentPos.copy(helpers.camTargetPos);
      helpers.lookCurrent.copy(helpers.lookTarget);

      return {
        type: 'hybridReader',
        supportsIdleSleep: true,
        isActiveMotion: function () {
          return state.flipping ||
            Math.abs(state.openProgress - state.targetOpen) > 0.005 ||
            state.mode === 'book_inspection' ||
            state.idleElapsed < 1.3;
        },
        openBook: function () {
          state.mode = 'hybrid_immersive';
          state.targetOpen = 1.0;
          state.idleElapsed = 0.0;
          applyCamera(state.mode);
        },
        closeBook: function () {
          state.targetOpen = 0.0;
          state.flipping = false;
          turningPage.mesh.visible = false;
          state.idleElapsed = 0.0;
        },
        flipPage: function (payload) {
          state.idleElapsed = 0.0;
          if (!state.pageTurnEnabled) return;
          state.flipping = true;
          state.flipForward = !(payload && payload.forward === false);
          state.flipProgress = 0.0;
          turningPage.mesh.visible = true;
        },
        setInspectMode: function (payload) {
          var inspect = !!(payload && payload.enabled);
          state.mode = inspect ? 'book_inspection' : 'hybrid_immersive';
          state.targetOpen = inspect ? 0.05 : 1.0;
          state.idleElapsed = 0.0;
          applyCamera(state.mode);
        },
        setEnvironment: function (payload) {
          state.idleElapsed = 0.0;
          state.pageTurnEnabled = !(payload && payload.pageTurnAnimationEnabled === false);
          applyReadingEnvironmentLights(helpers, payload);
        },
        rotateInspected: function (dx, dy, dz) {
          state.idleElapsed = 0.0;
          state.inspectRot.y += (dx || 0) * 0.012;
          state.inspectRot.x = Math.max(-1.1, Math.min(1.1, state.inspectRot.x + (dy || 0) * 0.012));
          state.inspectRot.z = Math.max(-0.85, Math.min(0.85, state.inspectRot.z + (dz || 0) * 0.012));
        },
        zoom: function (scale) {
          state.idleElapsed = 0.0;
          state.zoomScale = Math.max(0.65, Math.min(1.9, scale || 1.0));
          applyCamera(state.mode);
        },
        resetCamera: function () {
          state.idleElapsed = 0.0;
          state.zoomScale = 1.0;
          state.inspectRot = { x: -0.25, y: -0.45, z: 0.0 };
          applyCamera(state.mode);
        },
        update: function (dt, t, reducedMotion) {
          state.idleElapsed += dt;
          var rate = reducedMotion ? 1.0 : Math.min(1.0, dt * 4.2);
          state.openProgress += (state.targetOpen - state.openProgress) * rate;

          if (state.mode === 'book_inspection') {
            book.root.position.set(0, 0.04 + Math.sin(t * 1.1) * 0.018, 0.0);
            book.root.rotation.set(state.inspectRot.x, state.inspectRot.y, state.inspectRot.z);
            book.setPose(state.openProgress * 0.85, 0.0);
          } else {
            book.root.position.set(0, -0.34, 0.08);
            book.root.rotation.set(-0.82 + (1.0 - state.openProgress) * 0.28, 0.0, 0.0);
            var idleCurl = reducedMotion ? 0.1 : 0.06;
            book.setPose(state.openProgress * 0.90, idleCurl);
          }

          if (state.flipping) {
            state.flipProgress += reducedMotion ? 1.0 : dt * 2.3;
            if (state.flipProgress >= 1.0) {
              state.flipping = false;
              turningPage.mesh.visible = false;
            } else {
              turningPage.mesh.visible = true;
              turningPage.applyDeform(state.flipProgress, state.flipForward);
            }
          }
        }
      };
    },

    buildReadAloudScene: function (helpers, sceneData) {
      sceneData = sceneData || {};
      var env = sceneData.environment || {};
      var bookSpec = sceneData.book || {};
      applyReadingEnvironmentLights(helpers, env);
      buildReadingDeskSurface(helpers, env.preset || 'cozy_desk');

      var book = helpers.buildPhysicalBook(
        parseCss(bookSpec.frontColor, '#5B45A8'),
        parseCss(bookSpec.foilColor, '#F3D58D'),
        parseCss('#FBF5E8', '#FBF5E8'),
        bookSpec.title || 'Booklynn Read Aloud'
      );
      book.root.position.set(0, -0.20, 0.14);
      book.root.rotation.set(-0.62, -0.14, 0.0);
      book.root.scale.setScalar(0.86);
      helpers.scene.add(book.root);

      // Decorative playback acoustic halo (visualizes play/pause state only)
      var ringGroup = new THREE.Group();
      ringGroup.position.set(0, 0.32, -0.32);
      var rings = [];
      for (var i = 0; i < 3; i++) {
        var ringMat = helpers.trackMat(new THREE.MeshStandardMaterial({
          color: parseCss(bookSpec.foilColor, '#F3D58D'),
          emissive: parseCss('#9C82F2', '#9C82F2'),
          emissiveIntensity: 0.45,
          roughness: 0.35,
          transparent: true,
          opacity: 0.42 - i * 0.10
        }));
        var ring = new THREE.Mesh(
          helpers.trackGeo(new THREE.TorusGeometry(0.42 + i * 0.18, 0.012, 10, 48)),
          ringMat
        );
        ring.userData.baseRadius = 1.0;
        ringGroup.add(ring);
        rings.push(ring);
      }
      helpers.scene.add(ringGroup);

      // Physical bookmark tracking spoken progress
      var ribbonMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: 0xD95D5D,
        roughness: 0.65
      }));
      var ribbon = new THREE.Mesh(helpers.trackGeo(new THREE.BoxGeometry(0.04, 0.015, 0.68)), ribbonMat);
      ribbon.position.set(0, -0.17, 0.46);
      helpers.scene.add(ribbon);

      helpers.camTargetPos.set(0.0, 0.92, 2.25);
      helpers.lookTarget.set(0.0, -0.15, 0.05);
      helpers.camCurrentPos.copy(helpers.camTargetPos);
      helpers.lookCurrent.copy(helpers.lookTarget);

      var state = {
        isSpeaking: !!(sceneData.playback && sceneData.playback.isSpeaking),
        progress: (sceneData.playback && sceneData.playback.progressFraction) || 0.0,
        flipTimer: 0.0
      };

      return {
        type: 'readAloud',
        setPlaybackState: function (payload) {
          var prevChapter = state.chapter;
          state.isSpeaking = !!(payload && payload.isSpeaking);
          if (payload && typeof payload.progressFraction === 'number') {
            state.progress = Math.max(0, Math.min(1, payload.progressFraction));
          }
          if (payload && typeof payload.chapter === 'number' && payload.chapter !== prevChapter) {
            state.chapter = payload.chapter;
            state.flipTimer = 1.0;
          }
        },
        update: function (dt, t, reducedMotion) {
          var speed = state.isSpeaking && !reducedMotion ? 1.0 : 0.15;
          if (state.flipTimer > 0) {
            state.flipTimer = Math.max(0, state.flipTimer - dt * 1.4);
          }
          var flutter = state.flipTimer > 0
            ? Math.sin(state.flipTimer * Math.PI) * 0.85
            : (state.isSpeaking && !reducedMotion ? ((Math.sin(t * 1.4) + 1) * 0.12) : 0.05);
          book.setPose(0.84, flutter);
          book.root.rotation.y = -0.14 + (reducedMotion ? 0 : Math.sin(t * 0.45 * speed) * 0.05);

          ribbon.position.x = -0.34 + state.progress * 0.68;

          rings.forEach(function (ring, idx) {
            var pulse = state.isSpeaking && !reducedMotion
              ? 1.0 + Math.sin(t * 2.8 - idx * 0.85) * 0.075
              : 0.96;
            ring.scale.setScalar(pulse);
            ring.material.opacity = state.isSpeaking
              ? (0.50 - idx * 0.12)
              : (0.16 - idx * 0.03);
          });
        }
      };
    },

    buildJournalDeskScene: function (helpers, sceneData) {
      sceneData = sceneData || {};
      var notebooks = Array.isArray(sceneData.notebooks) ? sceneData.notebooks : [];
      var env = sceneData.environment || {};
      applyReadingEnvironmentLights(helpers, env);
      buildReadingDeskSurface(helpers, env.preset || 'cozy_desk');

      var texMod = window.Booklynn3DBookshelfModule && window.Booklynn3DBookshelfModule.textures;
      var edgeTex = texMod ? texMod.makeEdgeTexture(helpers.trackTex) : null;

      // Brass fountain pen prop on the right edge of the writing blotter
      var penMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: 0x261E3C,
        roughness: 0.35,
        metalness: 0.3
      }));
      var nibMat = helpers.trackMat(new THREE.MeshStandardMaterial({
        color: 0xE6C372,
        roughness: 0.25,
        metalness: 0.82
      }));
      var penGroup = new THREE.Group();
      var penBody = new THREE.Mesh(helpers.trackGeo(new THREE.CylinderGeometry(0.016, 0.014, 0.72, 12)), penMat);
      penBody.rotation.z = Math.PI * 0.5;
      var penNib = new THREE.Mesh(helpers.trackGeo(new THREE.ConeGeometry(0.014, 0.08, 12)), nibMat);
      penNib.rotation.z = -Math.PI * 0.5;
      penNib.position.x = 0.40;
      penGroup.add(penBody, penNib);
      penGroup.position.set(0.95, -0.47, 0.42);
      penGroup.rotation.y = 0.42;
      helpers.scene.add(penGroup);

      var state = {
        focusIndex: Math.max(0, Math.min(Math.max(0, notebooks.length - 1), sceneData.focusIndex || 0)),
        opened: !!sceneData.opened,
        items: []
      };

      var count = Math.max(1, Math.min(notebooks.length, 6));
      var spacing = 0.74;
      var startX = -((count - 1) * spacing) * 0.5;

      if (notebooks.length === 0) {
        var blankNb = helpers.buildPhysicalBook(
          parseCss('#4D3B68', '#4D3B68'),
          parseCss('#E7CA82', '#E7CA82'),
          parseCss('#FCF7ED', '#FCF7ED'),
          'Reading Journal'
        );
        blankNb.root.position.set(0, -0.34, 0.12);
        blankNb.root.rotation.set(-0.78, 0.0, 0.0);
        blankNb.root.scale.setScalar(0.74);
        helpers.scene.add(blankNb.root);
        state.items.push({ root: blankNb.root, book: blankNb, baseX: 0, openAmt: 0.1 });
      } else {
        for (var i = 0; i < count; i++) {
          var nb = notebooks[i];
          var matColor = nb.coverColor || '#4D3B68';
          var foilColor = nb.foilColor || '#E7CA82';
          var spineTex = texMod
            ? texMod.makeBookSpineTexture({ title: nb.title, author: nb.subtitle || '', spineColor: matColor, foilColor: foilColor }, helpers.trackTex)
            : null;
          var frontTex = texMod
            ? texMod.makeCoverFaceTexture({ title: nb.title, author: nb.subtitle || '', frontColor: matColor, foilColor: foilColor }, true, helpers.trackTex)
            : null;
          var backTex = texMod
            ? texMod.makeCoverFaceTexture({ title: nb.title, author: nb.subtitle || '', frontColor: matColor, foilColor: foilColor }, false, helpers.trackTex)
            : null;

          var coverMats = [
            helpers.trackMat(new THREE.MeshStandardMaterial({ map: edgeTex, roughness: 0.85 })),
            helpers.trackMat(new THREE.MeshStandardMaterial({ map: spineTex, roughness: 0.52 })),
            helpers.trackMat(new THREE.MeshStandardMaterial({ map: edgeTex, roughness: 0.85 })),
            helpers.trackMat(new THREE.MeshStandardMaterial({ map: edgeTex, roughness: 0.85 })),
            helpers.trackMat(new THREE.MeshStandardMaterial({ map: frontTex, roughness: 0.45 })),
            helpers.trackMat(new THREE.MeshStandardMaterial({ map: backTex, roughness: 0.52 }))
          ];
          var geo = helpers.trackGeo(new THREE.BoxGeometry(0.46, 0.64, 0.095));
          var mesh = new THREE.Mesh(geo, coverMats);
          mesh.castShadow = true;
          mesh.receiveShadow = true;
          mesh.userData = {
            pickType: 'notebook',
            index: i,
            notebookKey: nb.key,
            title: nb.title
          };
          var bx = startX + i * spacing;
          mesh.position.set(bx, -0.44, 0.08);
          mesh.rotation.set(-Math.PI * 0.44, 0.0, 0.0);
          helpers.scene.add(mesh);
          helpers.interactiveObjects.push(mesh);
          state.items.push({ root: mesh, book: null, baseX: bx, key: nb.key });
        }
      }

      function focusCamera(idx) {
        var cx = notebooks.length > 0 ? (startX + idx * spacing) : 0;
        helpers.camTargetPos.set(cx, 1.05, 2.20);
        helpers.lookTarget.set(cx, -0.34, 0.08);
      }

      focusCamera(state.focusIndex);
      helpers.camCurrentPos.copy(helpers.camTargetPos);
      helpers.lookCurrent.copy(helpers.lookTarget);

      return {
        type: 'journalDesk',
        setFocusIndex: function (index) {
          state.focusIndex = Math.max(0, Math.min(Math.max(0, state.items.length - 1), index || 0));
          focusCamera(state.focusIndex);
        },
        setOpened: function (payload) {
          state.opened = !!(payload && payload.opened);
        },
        update: function (dt, t, reducedMotion) {
          state.items.forEach(function (item, idx) {
            var isFocused = idx === state.focusIndex;
            if (item.book) {
              item.book.setPose(state.opened ? 0.86 : 0.14, 0.0);
            } else {
              var targetY = isFocused ? (state.opened ? -0.34 : -0.39) : -0.44;
              var targetRotY = isFocused && !reducedMotion ? Math.sin(t * 0.8) * 0.04 : 0.0;
              item.root.position.y += (targetY - item.root.position.y) * Math.min(1, dt * 6);
              item.root.rotation.y = targetRotY;
            }
          });
        }
      };
    }
  };
})();
