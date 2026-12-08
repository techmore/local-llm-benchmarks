# First visible text in Mac chat served by an iPhone 14 Pro

Four replies completed on the A16. The cold control first displayed the correct sentence at 52.570 s. The cold candidate displayed a preview after 38.245 s, finished at 68.240 s, and answered a different question about its identity. Both profiles answered the follow-up color question correctly. The candidate follow-up displayed its first words after 10.257 s and finished at 12.728 s. **We held the combined candidate.** Each table cell represents a single turn, and the cold responses differ in quality and output length.

| Order and profile | Initial submission | Turn | Mac first visible (s) | Mac final visible (s) | Phone dispatch to first visible fragment (s) | Phone prompt / output tokens | Thermal at turn completion |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| 1 · control | queued before launch | initial | 52.570 | 52.570 | 45.149 | 74 / 8 | nominal |
| 1 · control | queued before launch | follow-up | 18.586 | 18.586 | 11.147 | 30 / 2 | nominal |
| 2 · candidate | queued before launch | initial | 38.245 | 68.240 | 36.127 | 18 / 54 | fair |
| 2 · candidate | queued before launch | follow-up | 10.257 | 12.728 | 9.202 | 25 / 2 | fair |

The same Mac browser UI, phone app binary, checkpoint and Wi-Fi path served every trial. The browser clock started at form submission. It recorded the next foreground rendering opportunity after non-whitespace response text entered the viewport, and again for the completed reply. The control delivered only a completed answer, making its two browser timestamps equal. The candidate sent bounded cumulative previews during phone generation. The phone's native timing starts after dispatch and excludes browser queueing and display. The phone reports prompt tokens processed during generation; the candidate separately records prefix priming.

The control loaded the model on demand and polled for Mac jobs at eight-second intervals. The candidate combined a shorter system message, foreground model preparation when thermal and memory conditions allowed it, immediate dispatch through a pending request, and progressive delivery. The candidate also reuses a prepared conversation prefix when possible. The raw records indicate actual priming and retained-context status. Several settings changed together, and the profiles may deliver different generated lengths. These runs cannot isolate the benefit of any one change.

## Conditions and checks

- The two profiles used the same resident Q8 path, 2,048 context tokens, a 256 MiB expert cache and greedy decoding. The model was RadixArk Qwen4-35B-A3B-NVFP4 at revision `7d83fac3c8f038eebf69d6373e332853fb5001a7`. The Mac provided the shared chat window and history. The phone performed the inference.
- Each launch used an empty test conversation and its own paired relay. First turns used the same sentence-copy prompt. Three seconds after the final browser reply, the second turn asked for the boat's color. The iPhone remained awake with the app in the foreground.
- Cold trials queued the question before starting the phone app. In the idle trials the Mac submitted 45 seconds after requesting launch. That idle time is available for model prewarming and is outside browser-submit latency.
- Each run started after a separate thermal probe reported nominal or fair. The table records thermal state at turn completion. Across the four completed turns, 3 outputs matched the expected sentence or two-word color answer ignoring case and surrounding whitespace. All four replies matched the persisted test-conversation entries.

## Interrupted idle-start comparison

A third launch used the candidate profile with approximately 45 seconds available before the initial request. Browser session storage recorded a first visible preview at **7.738 s** after submit. The relay retained 111 characters of preview and no completed answer when the tests stopped during investigation of reported app exits. The follow-up was never submitted. The fourth launch, planned as an idle control, received no request. This leaves the idle comparison incomplete. The available trace does not establish the cause of an exit.

[Sanitized native timings and browser measurements](iphone14-shared-chat.json)
