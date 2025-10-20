# Infinite City Shader - Three.js Implementation

This project converts the "Infinite City" shader from Shadertoy (https://www.shadertoy.com/view/4df3DS) into a Three.js application using Vite and React.

## Features

- Real-time procedural city generation using Voronoi noise
- Mouse interaction for camera control
- Atmospheric fog and lighting effects

## Controls

- Move your mouse to control the camera angle
- The city will animate automatically over time

## Technical Details

- **Framework**: React + TypeScript + Vite
- **3D Library**: Three.js
- **Shaders**: Custom GLSL fragment and vertex shaders
- **Textures**: Uses channel0.png (noise) and channel1.png (reflection) textures

The shader implements:
- Voronoi noise for building placement
- Distance field ray marching
- Procedural building generation with random heights
- Atmospheric perspective and fog
- Realistic lighting and reflections

## Original Shader

This is based on the "Infinite City" shader by Hazel Quantock (2013) with Creative Commons Attribution-NonCommercial-ShareAlike 3.0 Unported License.
