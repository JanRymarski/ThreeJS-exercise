import React, { useEffect, useRef } from 'react';
import * as THREE from 'three';
import vertexShader from './shaders/vertex.glsl?raw';
import fragmentShader from './shaders/fragment.glsl?raw';

const App: React.FC = () => {
  const mountRef = useRef<HTMLDivElement>(null);
  const sceneRef = useRef<THREE.Scene | null>(null);
  const rendererRef = useRef<THREE.WebGLRenderer | null>(null);
  const materialRef = useRef<THREE.ShaderMaterial | null>(null);
  const rotationRef = useRef({ yaw: 0, pitch: 0 });
  const lastPointerRef = useRef<{ x: number; y: number } | null>(null);
  const uiRef = useRef<HTMLDivElement>(null);

useEffect(() => {
  if (!mountRef.current) return;

  // Scene & camera (full-screen quad)
  const scene = new THREE.Scene();
  sceneRef.current = scene;
  const camera = new THREE.OrthographicCamera(-1, 1, 1, -1, -1, 1);

  // Renderer
  const renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  renderer.setPixelRatio(dpr);
  renderer.setSize(window.innerWidth, window.innerHeight);
  mountRef.current.appendChild(renderer.domElement);
  rendererRef.current = renderer;

  // Textures
  const textureLoader = new THREE.TextureLoader();
  const noiseTexture = textureLoader.load('/channel0.png');
  const reflectionTexture = textureLoader.load('/channel1.png');
  [noiseTexture, reflectionTexture].forEach(t => {
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.minFilter = t.magFilter = THREE.LinearFilter;
  });

  // Shader material
  const material = new THREE.ShaderMaterial({
    uniforms: {
      iTime: { value: 0.0 },
      iResolution: { value: new THREE.Vector3(window.innerWidth, window.innerHeight, dpr) },
      // vec4(x, y, clickX, clickY)
      iMouse: { value: new THREE.Vector4(0, 0, 0, 0) },
      iChannel0: { value: noiseTexture },
      iChannel1: { value: reflectionTexture },
      uSkyMix: { value: 0.2 },        // 0..1
      uHeightScale: { value: 1.0 },   // 0.1..3.0
    },
    vertexShader,
    fragmentShader,
  });
  // @ts-ignore
  material.extensions = { derivatives: true };
  materialRef.current = material;

  // Full-screen quad
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), material);
  scene.add(mesh);

  // -------------------- Mouse Interaction --------------------
  let dragging = false;

  const onPointerDown = (e: PointerEvent) => {
    // Ignore pointer downs that start on the UI overlay (sliders, labels, etc.)
    if (uiRef.current && e.target instanceof Node && uiRef.current.contains(e.target)) return;
    dragging = true;
    lastPointerRef.current = { x: e.clientX, y: e.clientY };
  };

  const onPointerUp = () => {
    dragging = false;
    lastPointerRef.current = null;
  };

  const onPointerMove = (e: PointerEvent) => {
    // If pointer is over UI, do not rotate
    if (uiRef.current && e.target instanceof Node && uiRef.current.contains(e.target)) return;
    if (!materialRef.current) return;
    if (!dragging) return; // only update while pressed
    if (!lastPointerRef.current) {
      lastPointerRef.current = { x: e.clientX, y: e.clientY };
      return;
    }
    const dx = e.clientX - lastPointerRef.current.x;
    const dy = e.clientY - lastPointerRef.current.y;
    lastPointerRef.current = { x: e.clientX, y: e.clientY };

    // sensitivity in radians per pixel
    const sensitivity = 0.003;
    rotationRef.current.yaw += dx * sensitivity;
    rotationRef.current.pitch += dy * sensitivity;
    // clamp pitch to avoid flipping
    const maxPitch = Math.PI * 0.49;
    rotationRef.current.pitch = Math.max(-maxPitch, Math.min(maxPitch, rotationRef.current.pitch));

    // pass angles in iMouse.xy
    materialRef.current.uniforms.iMouse.value.x = rotationRef.current.yaw;
    materialRef.current.uniforms.iMouse.value.y = rotationRef.current.pitch;
  };

  // Resize
  const handleResize = () => {
    if (rendererRef.current && materialRef.current) {
      const width = window.innerWidth;
      const height = window.innerHeight;
      const dprNow = Math.min(window.devicePixelRatio || 1, 2);
      rendererRef.current.setPixelRatio(dprNow);
      rendererRef.current.setSize(width, height);
      materialRef.current.uniforms.iResolution.value.set(width, height, dprNow);
    }
  };

  // Animation
  const animate = () => {
    requestAnimationFrame(animate);
    if (materialRef.current) {
      materialRef.current.uniforms.iTime.value = performance.now() * 0.001;
    }
    if (rendererRef.current && sceneRef.current && camera) {
      rendererRef.current.render(sceneRef.current, camera);
    }
  };

  // Event listeners
  window.addEventListener('pointerdown', onPointerDown);
  window.addEventListener('pointerup', onPointerUp);
  window.addEventListener('pointermove', onPointerMove);
  window.addEventListener('resize', handleResize);
  animate();

  // Cleanup
  return () => {
    window.removeEventListener('pointerdown', onPointerDown);
    window.removeEventListener('pointerup', onPointerUp);
    window.removeEventListener('pointermove', onPointerMove);
    window.removeEventListener('resize', handleResize);
    if (rendererRef.current) {
      rendererRef.current.dispose();
      if (rendererRef.current.domElement.parentNode) {
        rendererRef.current.domElement.parentNode.removeChild(rendererRef.current.domElement);
      }
    }
    materialRef.current?.dispose();
  };
}, []);

  return (
    <div style={{ width: '100vw', height: '100vh', margin: 0, padding: 0, overflow: 'hidden', background: '#000', position: 'relative' }}>
      <div
        ref={mountRef}
        style={{ position: 'absolute', inset: 0 }}
      />
      <div
        ref={uiRef}
        style={{ position: 'absolute', top: 12, left: 12, padding: '10px 12px', background: 'rgba(0,0,0,0.45)', color: '#fff', borderRadius: 8, backdropFilter: 'blur(6px)', fontFamily: 'system-ui, -apple-system, Segoe UI, Roboto, sans-serif', width: 260 }}
      >
        <div style={{ fontWeight: 600, marginBottom: 8 }}>Change city</div>
        <label style={{ display: 'block', fontSize: 12, opacity: 0.9 }}>Sky color</label>
        <input
          type="range"
          min={0}
          max={1}
          step={0.01}
          defaultValue={0.2}
          onChange={(e) => {
            const v = parseFloat(e.currentTarget.value);
            if (materialRef.current) materialRef.current.uniforms.uSkyMix.value = v;
          }}
          style={{ width: '100%' }}
        />
        <div style={{ height: 8 }} />
        <label style={{ display: 'block', fontSize: 12, opacity: 0.9 }}>Building height</label>
        <input
          type="range"
          min={0.1}
          max={3}
          step={0.01}
          defaultValue={1}
          onChange={(e) => {
            const v = parseFloat(e.currentTarget.value);
            if (materialRef.current) materialRef.current.uniforms.uHeightScale.value = v;
          }}
          style={{ width: '100%' }}
        />
      </div>
    </div>
  );
};

export default App;
