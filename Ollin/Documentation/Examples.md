# Interactive sketches

Enable OSC and open the [Examples package](../Examples/Package.swift) in Xcode, or run the commands below from the repository root. Each sketch imports the local IllariKit package. The [shared canvas](../Examples/Shared/Study.swift) contains the connection, status strip and common controls.

All sketches start with `http://127.0.0.1:9001/config.json`. Set `ILLARI_URL` before launch or edit **Config URL** in Ollin's inspector (⌘/) and click **Reload** or press **R**. The bottom strip shows discovery, session state, reason and the last client diagnostic. Use the page arrows for longer lists.

**App default** omits transition time. Click the slider for 0...60 seconds or enter a precise value in the inspector and turn off Use App Default. Zero requests an immediate change. Loading a configuration or previewing an animation without playback sends no lighting commands. Begin at low gain and check power before increasing brightness.

## 01 · [Color Picker](../Examples/01-ColorPicker/ColorPicker.swift)

`swift run --package-path Ollin/Examples ColorPicker`

Check lights and rooms in either view. Select all adds the current view. Clear resets both. Overlapping selections prefer room commands. Drag horizontally for hue and vertically for saturation. Lightness changes the local color. Brightness changes output gain independently. Temperature uses the common Kelvin range of the selected CT targets. **Apply** requests the preview with gain, while On and Off control retained intent. Editing the active color or gain sends live changes to the selection.

Set **Input Port** to a free UDP port to enable Ollin OSCReceiver, or zero to disable it. On a trusted network, send one number per message to this Mac. The receiver drives the same inspector parameters as the canvas.

| Address | Input |
|---|---|
| `/picker/hue` | 0...1 turns |
| `/picker/saturation`, `/picker/lightness`, `/picker/brightness` | 0...1 |
| `/picker/temperature` | Kelvin, limited by the active range in Temperature mode |
| `/picker/transition` | 0...60 seconds, with Use App Default disabled |

## 02 · [Scene Launcher](../Examples/02-SceneLauncher/SceneLauncher.swift)

`swift run --package-path Ollin/Examples SceneLauncher`

Choose a room and click a scene tile. The same scene slug in another room is a separate resource. Repeated clicks request repeated recalls. The highlight is the last request, including attempts blocked by ownership. Check diagnostics for conflicts. Empty rooms have no scene tiles.

## 03 · [Gradient Designer](../Examples/03-GradientDesigner/GradientDesigner.swift)

`swift run --package-path Ollin/Examples GradientDesigner`

Choose Standard or Realtime, then select an eligible light. For Realtime, start the configured area and wait for streaming. Build a local preview and click **Send curve** to replace the curve and enable live edits. Turn on output separately if needed.

Click empty space along the strip to insert the current tint. Select a handle and change **Tint** in the inspector for full point replacement. Adjust **Point Hue** and click **Set hue** for a partial edit. Drag an interior point to replace the complete curve, or use Remove. Endpoints stay fixed. Set gain sends inspector gain independently. Resend the curve if the app and preview diverge. Local previews approximate device interpolation and gamut.

## 04 · [Realtime Playground](../Examples/04-RealtimePlayground/RealtimePlayground.swift)

`swift run --package-path Ollin/Examples RealtimePlayground`

Verify the area name and members. **Start** checks idle and requests streaming. Wait for readiness, then press **Play**. **All** distributes the wave over individual members, **One** selects one light, **Room** selects a fully contained room and **Area** sends one aggregate color. Use On and Off for logical power. The inspector controls speed, spread, saturation, gain and gradient sampling on compatible individual lights.

The bars animate locally even while paused. The swatches represent generated target colors. Pause freezes requests and Stop releases a locally initiated session. Standard power controls at lower left address only explicitly selected outside lights. Verify idle before closing.
