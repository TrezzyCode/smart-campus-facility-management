# UniServe product film source

The current silent56-second film uses actual Flutter screens with fictional data.
The [MP4](../media/uniserve-product-silent.mp4) and [GIF](../media/uniserve-product.gif)
are also linked from the repository homepage. This optional source folder is not
required to build or run the Android application.

Install Node.js and npm, then run in this folder:

```sh
npm install
npm run render
```

The output is `out/uniserve-product-silent.mp4`. The renderer may download a browser
on its first run. Set `CHROME_PATH` when using `render-qa.mjs` with an existing Chrome
installation. Fonts and demonstration textures are stored locally in `public/`.
`src/Film.tsx` contains the scenes and timing. `src/workbench.ts` provides the optional
scene-editing manifest. Remotion, React and copied components retain their respective
licenses; no audio or real user records are included.
