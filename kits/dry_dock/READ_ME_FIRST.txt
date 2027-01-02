CRIMEAN BRIDGE (KERCH), RAIL AND ROAD
FREE BASIC EDITION, version 1.0
by Robi Struyf, Nordstar Digital

Both arches of the Crimean Bridge, small enough for any computer: 8,022 triangles, one material, one texture.
For infographics, news graphics, small games, web pages and lessons.

There are also two paid versions with far more detail. See chapter 7.


1. WHAT DO YOU WANT TO MAKE?
----------------------------
A news graphic, without any 3D program   folder Status_Map: double-click Bridge_Status_Map.html
A drawing in Illustrator, Figma, Affinity folder Vector_Drawings_SVG
A picture to put on a background          folder Cutout_Pictures_PNG
Your own render in Blender                folder Blender
A web page or a phone game                folder GLB
A game in Unity or Unreal                 folder FBX
Any other 3D program                      folder OBJ


2. STATUS MAP: A NEWS GRAPHIC IN ONE MINUTE
-------------------------------------------
Works in Chrome, Edge, Firefox and Safari. No installation, no internet: nothing you type leaves your computer.
1. Double-click Bridge_Status_Map.html.
2. Drag to turn the bridge, scroll to zoom. Or use the buttons under View.
3. Click a part of the bridge. Every click gives the next status: open, limited, closed, highlighted, no longer there.
   You can also choose from the list on the right.
4. Fill in title, date and source. Under "Your own words" you change the texts, also into another language.
5. Click "Save picture". You get a PNG of 3840 x 2160.
Background "Transparent" gives a picture you can lay over a map or a video.
The page does not know the real situation. You fill it in. The model shows the bridge as it was built, without the damage since 2022.


3. BLENDER: YOUR FIRST PICTURE
------------------------------
Blender is free: blender.org. The file was made with version 5.3.
1. Unpack the whole folder. Keep KerchBridge_Basic.blend and the PNG side by side.
2. Double-click KerchBridge_Basic.blend.
3. Press F12. That is your first picture. Save it with Image > Save As.

Another view         Outliner (list at the top right): open "Scene (sea, sun, cameras)", click a camera,
                     then View > Cameras > Set Active Object as Camera. There are seven.
Look around          hold the middle mouse button and drag. Scroll to zoom.
Hide a part          click the eye beside its name.
Move the sun         click "Sun", press R twice and move the mouse.
Another colour       click a part. Material tab: click the number beside the material name (the part gets its own copy),
                     click the yellow dot beside Base Color, choose Remove, choose a colour.
No background        hide "Sea" (also click the camera icon). Render tab > Film > Transparent. Save as PNG.
The same steps are in the file itself: Text Editor, READ_ME_FIRST.


4. WEB AND GAMES
----------------
KerchBridge_Basic.glb          8,022 triangles, 10 objects, 0.7 MB
KerchBridge_Basic_Mobile.glb   3,690 triangles, 10 objects, 0.4 MB
One material and one texture: a game engine can draw the whole bridge in very few steps.
Smallest web page (put both files on a web server):
  <script type="module" src="https://ajax.googleapis.com/ajax/libs/model-viewer/4.0.0/model-viewer.min.js"></script>
  <model-viewer src="KerchBridge_Basic.glb" camera-controls style="width:100%;height:500px"></model-viewer>
Unity and Unreal: import the FBX, give the material the texture KerchBridge_Basic_BaseColor.png if it is not linked by itself.
Use the Mobile version as the far level of detail (LOD1). It has the same names, size and origin.


5. HOW IT IS BUILT UP
---------------------
Rail_Arch            the two ribs of the railway arch, with braces
Rail_Hangers         the hangers of the railway arch
Rail_Truss           the steel truss with the track
Rail_Deck            track and deck on both sides
Road_Arch            the two ribs of the road arch, with braces
Road_Hangers         the crossing cables
Road_Deck            four lanes
Railings             railings and crash barriers
Piers                piers and foundations above the water
Fairway_Protection   the round islands beside the shipping channel

Units: metres, true size. Length 505 m, width 166 m, height 87 m above the water.
Origin: sea level, halfway between both bridges, in the middle of the arches. X = along the bridge towards Kerch, Z = up (Y is up in the GLB).
Texture: 1024 x 1024, one strip per material. You can paint over it: every strip runs the full width.


6. GOOD TO KNOW
---------------
- The real bridge is about 19 km long. This is the part around the arches, with two short spans on each side.
- Shapes are simplified: no bolts, stairs, lamps, cables or stones. Hidden parts are estimated. Not for engineering or measuring.
- The model shows the bridge as built, not its present state.
- Licence: Royalty Free License of CGTrader, No AI. Use it in your own and in client work, news included.
  You may not sell or share the files themselves. Mentioning "3D model: Nordstar Digital" is kind, not required.


7. NEED MORE DETAIL?
--------------------
Same bridge, two paid versions on CGTrader. Search for "Crimean Kerch Bridge Nordstar Digital", or see MORE_DETAIL_Paid_Editions.jpg.

DETAILED EDITION: about 21 million triangles, 54 materials with textures up to 4096 x 4096, bolted joints, stairs, walkways,
lamps, about 895 m of bridge with pile foundations. For aerial shots and medium close-ups.

ULTIMATE DETAILED EDITION: about 489 million triangles, 610 materials, loose track stones, rust and rain marks,
sea, coast and town, nine scenes of light and weather, trains, road vehicles and ships,
and the damage of 2022 to 2026 by date, with sources, as 3D reconstruction. For close-ups, film and news in depth.
