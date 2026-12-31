<script lang="ts">
import Card from "../../lib/Card.svelte";
import Footer from "../../lib/Footer.svelte";
import Head from "../../lib/Head.svelte";
</script>

<Head
  title="Install Spellbook on macOS from source"
  description="Build the Spellbook app from source on your Mac: the tools you need, the commands, the first launch and how to remove it."
/>

<main id="top">
  <section class="hero hero--install ground-alt" data-enter>
    <div class="wrap">
      <div class="split">
        <div>
          <h1>Install Spellbook on your Mac</h1>
          <p class="lead">There is no download file yet. You get the source from GitHub and build the app on your Mac with one command.</p>
          <p class="os" id="os" role="status">Spellbook is only for macOS today.</p>
          <p class="btn-row">
            <a class="btn btn--primary" href="https://github.com/adhamhaithameid/spellbook">Get Spellbook on GitHub</a>
            <a class="btn btn--secondary" href="#tools">Read the steps</a>
          </p>
        </div>
        <ul class="hand big" data-hand="right" aria-hidden="true">
          <li><Card tag="div" id="tdd" /></li>
          <li><Card tag="div" id="cause" /></li>
          <li><Card tag="div" id="ship" /></li>
        </ul>
      </div>
    </div>
  </section>

  <section class="section" id="tools">
    <div class="wrap">
      <div class="head">
        <h2>Two tools to install first</h2>
        <p>Both are free. Skip the one that you already have.</p>
      </div>
      <ul class="tiles">
        <li>
          <h3>Xcode 26 or later</h3>
          <p>Get it from the <a href="https://apps.apple.com/app/xcode/id497799835">App Store</a>, open it once, then check the version.</p>
          <div class="cmd"><code>xcodebuild -version</code><button class="text-btn" type="button" data-copy="xcodebuild -version" aria-label="Copy xcodebuild -version">Copy</button></div>
        </li>
        <li>
          <h3>Rust, with rustup</h3>
          <p>Follow the steps on <a href="https://rustup.rs">rustup.rs</a>. The project then selects its own Rust version.</p>
          <div class="cmd"><code>rustup --version</code><button class="text-btn" type="button" data-copy="rustup --version" aria-label="Copy rustup --version">Copy</button></div>
        </li>
      </ul>
    </div>
  </section>

  <section class="section ground-alt" id="build">
    <div class="wrap">
      <div class="head">
        <h2>Build the app from source</h2>
        <p>Run these commands in Terminal, one after the other.</p>
      </div>
      <div class="split">
        <ol class="steps">
          <li><h3>Get the source</h3><div class="cmd"><code>git clone https://github.com/adhamhaithameid/spellbook.git</code><button class="text-btn" type="button" data-copy="git clone https://github.com/adhamhaithameid/spellbook.git" aria-label="Copy git clone https://github.com/adhamhaithameid/spellbook.git">Copy</button></div><div class="cmd"><code>cd spellbook</code><button class="text-btn" type="button" data-copy="cd spellbook" aria-label="Copy cd spellbook">Copy</button></div></li>
          <li><h3>Build the app</h3><div class="cmd"><code>apps/macos/Scripts/build.sh release</code><button class="text-btn" type="button" data-copy="apps/macos/Scripts/build.sh release" aria-label="Copy apps/macos/Scripts/build.sh release">Copy</button></div></li>
          <li><h3>Open the folder with the app</h3><div class="cmd"><code>open apps/macos/build</code><button class="text-btn" type="button" data-copy="open apps/macos/build" aria-label="Copy open apps/macos/build">Copy</button></div></li>
        </ol>
        <div class="finder">
          <h3>Move the app to Applications</h3>
          <p>The build puts <strong>Spellbook.app</strong> in this folder. Drag it into your Applications folder and open it from there.</p>
          <p class="path">spellbook/<wbr />apps/<wbr />macos/<wbr />build/<wbr /><strong>Spellbook.app</strong></p>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="first">
    <div class="wrap">
      <div class="head">
        <h2>First launch and the hotkey</h2>
        <p>The search window opens when you start the app. After that, Spellbook stays in the menu bar and has no Dock icon.</p>
      </div>
      <div class="split">
        <div class="desktop" aria-hidden="true">
          <div class="menubar"><span class="menubar__icon"></span></div>
          <div class="menu"><span>Open Spellbook</span><span>Library</span><span>Settings…</span><span>Quit Spellbook</span></div>
          <div class="mini">
            <ul class="hand" data-hand="left">
              <li><Card tag="div" id="frontend" /></li>
              <li><Card tag="div" id="tdd" /></li>
            </ul>
            <ul class="hand" data-hand="right">
              <li><Card tag="div" id="cause" /></li>
              <li><Card tag="div" id="plan" /></li>
            </ul>
          </div>
        </div>
        <div class="facts">
          <h3>Open Spellbook</h3>
          <p>Press <kbd>⌥ Space</kbd> in any app. Settings let you choose a window, a dock, the notch or your hands of cards.</p>
          <h3>Change the hotkey</h3>
          <p>Click the menu bar icon with the right button and choose Settings. If another app already uses the keys, the menu bar icon still works.</p>
          <h3>Permissions</h3>
          <p>Dragging a card into a text box and copying a card need none. To add a card that you drop elsewhere on a window, allow Accessibility. Spellbook asks the first time.</p>
        </div>
      </div>
    </div>
  </section>

  <section class="section" id="remove">
    <div class="wrap">
      <div class="head">
        <h2>Remove Spellbook from your Mac</h2>
        <p>Your skills stay where they are. They belong to your coding agents, so Spellbook leaves them in place.</p>
      </div>
      <ol class="tiles">
        <li>
          <h3>Quit the app</h3>
          <p>Click the menu bar icon with the right button and choose Quit Spellbook.</p>
        </li>
        <li>
          <h3>Delete the app</h3>
          <p>Move Spellbook from the Applications folder to the Trash.</p>
        </li>
        <li>
          <h3>Delete your cards</h3>
          <p>This folder holds your prompts, combos and settings. Move it to the Trash.</p>
          <div class="cmd"><code>open ~/Library/Application\ Support/dev.spellbook.desktop</code><button class="text-btn" type="button" data-copy="open ~/Library/Application\ Support/dev.spellbook.desktop" aria-label="Copy open ~/Library/Application\ Support/dev.spellbook.desktop">Copy</button></div>
        </li>
        <li>
          <h3>Delete the source</h3>
          <p>Move the spellbook folder that you got from GitHub to the Trash. The build files in it are large.</p>
        </li>
      </ol>
    </div>
  </section>
</main>

<Footer page="install">
      <div>
        <h2>Try a cast on this site first</h2>
        <p>The first page has two hands of cards and a message box. You need no install for that.</p>
        <p class="btn-row"><a class="btn btn--primary" href="./">Try the cards</a></p>
      </div>
      <ul class="hand" data-hand="left" aria-hidden="true">
        <li><Card tag="div" id="cause" look="desk" /></li>
        <li><Card tag="div" id="tdd" look="tarot" /></li>
        <li><Card tag="div" id="ship" look="ticket" /></li>
        <li><Card tag="div" id="explain" look="trading" /></li>
        <li><Card tag="div" id="docs" look="arcane" /></li>
      </ul>
</Footer>
