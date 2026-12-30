# Third-party code

## MoveCheck

Source: https://github.com/studio-kits/roblox-agent-skills (commit 1d269ca), MIT.

What was taken: the movement check (distance credit for speed and rising, the five ground rays, the air timer, the
allow window and the rejection of NaN positions). It is the base of `src/Parry/Movement.luau`.

It has been changed: the engine calls are passed in; its own player tracking and flag callback were removed; kinds were
renamed and can be switched off one by one; windows for moved and put-back players, a lag excuse, a "thrown" excuse, a
separate limit for hanging still in the air and the reset after an allow were added.

License text of the original:

```
MIT License

Copyright (c) 2026 Roblox Agent Skills contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```
