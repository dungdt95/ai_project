/// Trả về giao diện Web App Desktop (Spotify-style, thuần HTML/CSS/JS, offline 100%)
/// dùng cho Edge/Chrome `--app=http://127.0.0.1:<port>`.
String buildPcWebUiHtml() => _pcWebUiHtml;

const String _pcWebUiHtml = r'''<!DOCTYPE html>
<html lang="vi">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>Music Player</title>
  <style>
    :root {
      --bg-base: #121212;
      --bg-surface: #181818;
      --bg-elevated: #242424;
      --bg-hover: #2a2a2a;
      --border: #2e2e2e;
      --text: #ffffff;
      --text-muted: #b3b3b3;
      --text-dim: #7a7a7a;
      --accent: #1DB954;
      --accent-hover: #1ed760;
      --danger: #e74c3c;
      --sidebar-w: 220px;
      --player-h: 84px;
      --lyrics-w: 340px;
    }

    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      height: 100%;
      background: var(--bg-base);
      color: var(--text);
      font-family: 'Segoe UI', system-ui, -apple-system, sans-serif;
      font-size: 14px;
      overflow: hidden;
      user-select: none;
    }

    button, input, select, textarea {
      font-family: inherit;
      color: inherit;
    }

    .app-shell {
      display: grid;
      grid-template-columns: var(--sidebar-w) 1fr auto;
      grid-template-rows: 1fr var(--player-h);
      height: 100vh;
      width: 100vw;
    }

    /* Sidebar */
    .sidebar {
      grid-column: 1;
      grid-row: 1;
      background: #000000;
      padding: 20px 12px;
      display: flex;
      flex-direction: column;
      gap: 8px;
      border-right: 1px solid #1f1f1f;
    }

    .brand {
      display: flex;
      align-items: center;
      gap: 10px;
      padding: 4px 12px 18px;
      font-size: 18px;
      font-weight: 700;
      letter-spacing: -0.3px;
    }

    .brand-icon {
      width: 32px;
      height: 32px;
      border-radius: 50%;
      background: var(--accent);
      color: #000;
      display: grid;
      place-items: center;
      flex-shrink: 0;
    }

    .nav-btn {
      display: flex;
      align-items: center;
      gap: 12px;
      padding: 11px 14px;
      border-radius: 8px;
      border: none;
      background: transparent;
      color: var(--text-muted);
      font-size: 14px;
      font-weight: 600;
      cursor: pointer;
      text-align: left;
      transition: background 0.15s, color 0.15s;
    }

    .nav-btn:hover { background: #1a1a1a; color: var(--text); }
    .nav-btn.active { background: #222222; color: var(--text); }
    .nav-btn.active svg { color: var(--accent); }

    .sidebar-footer {
      margin-top: auto;
      padding: 12px;
      background: #141414;
      border-radius: 8px;
      font-size: 12px;
      color: var(--text-muted);
      line-height: 1.5;
    }

    .status-dot {
      display: inline-block;
      width: 8px;
      height: 8px;
      border-radius: 50%;
      background: var(--accent);
      margin-right: 6px;
    }

    /* Main Content */
    .main-area {
      grid-column: 2;
      grid-row: 1;
      overflow-y: auto;
      padding: 24px 28px;
      background: linear-gradient(180deg, #1d2b22 0%, var(--bg-base) 220px);
    }

    .main-area::-webkit-scrollbar,
    .lyrics-body::-webkit-scrollbar,
    .sync-logs::-webkit-scrollbar {
      width: 8px;
    }
    .main-area::-webkit-scrollbar-thumb,
    .lyrics-body::-webkit-scrollbar-thumb,
    .sync-logs::-webkit-scrollbar-thumb {
      background: #3a3a3a;
      border-radius: 4px;
    }

    .view { display: none; }
    .view.active { display: block; }

    .page-header {
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      justify-content: space-between;
      gap: 12px;
      margin-bottom: 18px;
    }

    .page-title {
      font-size: 26px;
      font-weight: 700;
      letter-spacing: -0.5px;
    }

    .btn {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      gap: 7px;
      padding: 9px 16px;
      border-radius: 999px;
      border: none;
      background: var(--bg-elevated);
      color: var(--text);
      font-size: 13px;
      font-weight: 600;
      cursor: pointer;
      transition: background 0.15s, transform 0.1s;
    }
    .btn:hover { background: #333333; }
    .btn:active { transform: scale(0.98); }
    .btn:disabled { opacity: 0.55; cursor: not-allowed; }
    .btn-primary { background: var(--accent); color: #000; }
    .btn-primary:hover { background: var(--accent-hover); }
    .btn-danger { background: rgba(231, 76, 60, 0.16); color: #ff7675; }
    .btn-danger:hover { background: rgba(231, 76, 60, 0.28); }
    .btn-sm { padding: 6px 12px; font-size: 12px; }

    .toolbar {
      display: flex;
      flex-wrap: wrap;
      align-items: center;
      gap: 10px;
      margin-bottom: 18px;
    }

    .search-box {
      position: relative;
      flex: 1;
      min-width: 220px;
      max-width: 420px;
    }

    .search-box input {
      width: 100%;
      padding: 10px 14px 10px 36px;
      border-radius: 999px;
      border: 1px solid #333;
      background: #1e1e1e;
      font-size: 13px;
      outline: none;
    }
    .search-box input:focus { border-color: var(--accent); }
    .search-box svg {
      position: absolute;
      left: 12px;
      top: 50%;
      transform: translateY(-50%);
      color: var(--text-muted);
      pointer-events: none;
    }

    .pill-group { display: flex; gap: 6px; }
    .pill {
      padding: 7px 14px;
      border-radius: 999px;
      border: none;
      background: #232323;
      color: var(--text-muted);
      font-size: 13px;
      font-weight: 600;
      cursor: pointer;
    }
    .pill.active { background: #fff; color: #000; }

    select.sort-select {
      padding: 8px 12px;
      border-radius: 999px;
      border: 1px solid #333;
      background: #1e1e1e;
      font-size: 13px;
      outline: none;
      cursor: pointer;
    }

    /* Song list */
    .song-list {
      display: flex;
      flex-direction: column;
      gap: 4px;
    }

    .song-row {
      display: grid;
      grid-template-columns: 44px 1fr auto;
      align-items: center;
      gap: 12px;
      padding: 8px 12px;
      border-radius: 8px;
      cursor: pointer;
      transition: background 0.12s;
    }
    .song-row:hover { background: rgba(255, 255, 255, 0.07); }
    .song-row.playing { background: rgba(29, 185, 84, 0.14); }

    .cover-box {
      width: 44px;
      height: 44px;
      border-radius: 6px;
      background: #282828;
      display: grid;
      place-items: center;
      overflow: hidden;
      flex-shrink: 0;
      position: relative;
    }
    .cover-box img {
      width: 100%;
      height: 100%;
      object-fit: cover;
      display: block;
    }

    .song-meta { min-width: 0; }
    .song-title {
      font-size: 14px;
      font-weight: 600;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }
    .song-row.playing .song-title { color: var(--accent); }
    .song-sub {
      font-size: 12px;
      color: var(--text-muted);
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
      margin-top: 2px;
    }

    .row-actions {
      display: flex;
      align-items: center;
      gap: 4px;
    }

    .icon-btn {
      width: 32px;
      height: 32px;
      border-radius: 50%;
      border: none;
      background: transparent;
      color: var(--text-muted);
      display: grid;
      place-items: center;
      cursor: pointer;
      transition: background 0.12s, color 0.12s;
    }
    .icon-btn:hover { background: rgba(255, 255, 255, 0.1); color: var(--text); }
    .icon-btn.fav { color: var(--accent); }
    .icon-btn.danger:hover { color: #ff7675; background: rgba(231, 76, 60, 0.15); }

    .empty-state {
      text-align: center;
      padding: 56px 20px;
      color: var(--text-muted);
      background: rgba(255, 255, 255, 0.03);
      border-radius: 12px;
      border: 1px dashed #2e2e2e;
    }
    .empty-state h3 { color: var(--text); margin-bottom: 8px; font-size: 17px; }
    .empty-state p { margin-bottom: 16px; line-height: 1.5; }

    /* Playlists */
    .playlist-grid {
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
      gap: 16px;
      margin-bottom: 24px;
    }
    .pl-card {
      background: var(--bg-surface);
      padding: 16px;
      border-radius: 10px;
      border: 1px solid transparent;
      cursor: pointer;
      transition: background 0.15s, border-color 0.15s;
    }
    .pl-card:hover { background: var(--bg-elevated); }
    .pl-card.active { border-color: var(--accent); background: #1e2a22; }
    .pl-name { font-size: 16px; font-weight: 700; margin-bottom: 4px; }
    .pl-count { font-size: 12px; color: var(--text-muted); }

    /* YouTube */
    .yt-list { display: flex; flex-direction: column; gap: 10px; }
    .yt-card {
      display: grid;
      grid-template-columns: 120px 1fr auto;
      align-items: center;
      gap: 14px;
      padding: 10px;
      border-radius: 10px;
      background: var(--bg-surface);
    }
    .yt-thumb {
      width: 120px;
      height: 68px;
      border-radius: 6px;
      object-fit: cover;
      background: #282828;
    }

    /* Sync Tab */
    .sync-grid {
      display: grid;
      grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
      gap: 16px;
      margin-bottom: 18px;
    }
    .card {
      background: var(--bg-surface);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 18px;
    }
    .card h3 { font-size: 15px; margin-bottom: 12px; }
    .pin-display {
      font-size: 36px;
      font-weight: 800;
      letter-spacing: 6px;
      color: var(--accent);
      font-family: Consolas, monospace;
      margin: 8px 0 14px;
    }
    .ip-row {
      display: flex;
      align-items: center;
      justify-content: space-between;
      padding: 8px 10px;
      background: #121212;
      border-radius: 8px;
      margin-bottom: 8px;
      font-family: Consolas, monospace;
    }
    .steps { padding-left: 18px; color: var(--text-muted); line-height: 1.8; }
    .sync-logs {
      max-height: 220px;
      overflow-y: auto;
      background: #0d0d0d;
      border: 1px solid #262626;
      border-radius: 8px;
      padding: 10px 12px;
      font-family: Consolas, monospace;
      font-size: 12px;
      color: var(--text-muted);
      line-height: 1.6;
    }

    /* Lyrics Panel */
    .lyrics-panel {
      grid-column: 3;
      grid-row: 1;
      width: var(--lyrics-w);
      background: #141414;
      border-left: 1px solid #242424;
      display: none;
      flex-direction: column;
      overflow: hidden;
    }
    .lyrics-panel.open { display: flex; }
    .lyrics-header {
      padding: 16px;
      border-bottom: 1px solid #242424;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 8px;
    }
    .lyrics-body {
      flex: 1;
      overflow-y: auto;
      padding: 18px 16px;
      user-select: text;
    }
    .lyric-line {
      padding: 7px 8px;
      border-radius: 6px;
      color: var(--text-muted);
      font-size: 15px;
      line-height: 1.5;
      cursor: pointer;
      transition: color 0.15s, background 0.15s;
    }
    .lyric-line:hover { background: rgba(255, 255, 255, 0.05); color: var(--text); }
    .lyric-line.active {
      color: var(--accent);
      font-weight: 700;
      font-size: 17px;
      background: rgba(29, 185, 84, 0.1);
    }
    .lyrics-editor textarea {
      width: 100%;
      min-height: 300px;
      background: #0d0d0d;
      border: 1px solid #333;
      border-radius: 8px;
      padding: 10px;
      resize: vertical;
      font-size: 13px;
      line-height: 1.5;
      margin-bottom: 10px;
    }

    /* Player Bar */
    .player-bar {
      grid-column: 1 / -1;
      grid-row: 2;
      height: var(--player-h);
      background: #181818;
      border-top: 1px solid #282828;
      padding: 0 18px;
      display: grid;
      grid-template-columns: 1fr 1.6fr 1fr;
      align-items: center;
      gap: 16px;
    }

    .now-playing {
      display: flex;
      align-items: center;
      gap: 12px;
      min-width: 0;
    }
    .now-playing .cover-box { width: 52px; height: 52px; }

    .player-center {
      display: flex;
      flex-direction: column;
      align-items: center;
      gap: 6px;
    }
    .controls {
      display: flex;
      align-items: center;
      gap: 10px;
    }
    .play-btn {
      width: 38px;
      height: 38px;
      border-radius: 50%;
      border: none;
      background: var(--accent);
      color: #000;
      display: grid;
      place-items: center;
      cursor: pointer;
    }
    .play-btn:hover { background: var(--accent-hover); transform: scale(1.04); }

    .seek-row {
      width: 100%;
      max-width: 540px;
      display: flex;
      align-items: center;
      gap: 8px;
      font-size: 11px;
      color: var(--text-muted);
      font-variant-numeric: tabular-nums;
    }

    input[type="range"] {
      accent-color: var(--accent);
      cursor: pointer;
      height: 4px;
    }
    .seek-row input[type="range"] { flex: 1; }

    .player-right {
      display: flex;
      align-items: center;
      justify-content: flex-end;
      gap: 8px;
    }
    .vol-slider { width: 90px; }

    /* Modal & Toast */
    .modal-backdrop {
      position: fixed;
      inset: 0;
      background: rgba(0, 0, 0, 0.72);
      display: none;
      place-items: center;
      z-index: 100;
      padding: 16px;
    }
    .modal-backdrop.open { display: grid; }
    .modal {
      width: 100%;
      max-width: 420px;
      background: #222;
      border: 1px solid #383838;
      border-radius: 12px;
      padding: 20px;
    }
    .modal h3 { font-size: 17px; margin-bottom: 10px; }
    .modal p { color: var(--text-muted); line-height: 1.5; margin-bottom: 16px; }
    .modal input[type="text"], .modal input[type="number"] {
      width: 100%;
      padding: 10px 12px;
      border-radius: 8px;
      border: 1px solid #444;
      background: #141414;
      margin-bottom: 14px;
      outline: none;
    }
    .modal-actions {
      display: flex;
      justify-content: flex-end;
      gap: 8px;
    }
    .pl-pick-list {
      display: flex;
      flex-direction: column;
      gap: 6px;
      max-height: 240px;
      overflow-y: auto;
      margin-bottom: 14px;
    }
    .pl-pick-item {
      padding: 10px 12px;
      border-radius: 8px;
      background: #161616;
      border: 1px solid #333;
      cursor: pointer;
      text-align: left;
    }
    .pl-pick-item:hover { border-color: var(--accent); }

    .toast {
      position: fixed;
      bottom: 100px;
      left: 50%;
      transform: translateX(-50%);
      background: #282828;
      border: 1px solid #3d3d3d;
      color: #fff;
      padding: 10px 18px;
      border-radius: 999px;
      font-size: 13px;
      font-weight: 500;
      z-index: 200;
      opacity: 0;
      pointer-events: none;
      transition: opacity 0.2s;
    }
    .toast.show { opacity: 1; }

    @media (max-width: 920px) {
      .app-shell { grid-template-columns: 72px 1fr auto; }
      .brand span, .nav-btn span, .sidebar-footer { display: none; }
      .lyrics-panel.open {
        position: fixed;
        right: 0;
        top: 0;
        bottom: var(--player-h);
        z-index: 50;
      }
    }
  </style>
</head>
<body>
  <div class="app-shell">
    <!-- Sidebar -->
    <aside class="sidebar">
      <div class="brand">
        <div class="brand-icon">
          <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor">
            <path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/>
          </svg>
        </div>
        <span>Music Player</span>
      </div>

      <button class="nav-btn active" data-tab="library">
        <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
          <path d="M4 6H2v14c0 1.1.9 2 2 2h14v-2H4V6zm16-4H8c-1.1 0-2 .9-2 2v12c0 1.1.9 2 2 2h12c1.1 0 2-.9 2-2V4c0-1.1-.9-2-2-2zm-3 10.5c0 1.38-1.12 2.5-2.5 2.5S12 13.88 12 12.5s1.12-2.5 2.5-2.5c.57 0 1.08.19 1.5.51V5h3v2h-2v5.5z"/>
        </svg>
        <span>Thư viện</span>
      </button>

      <button class="nav-btn" data-tab="playlists">
        <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
          <path d="M15 6H3v2h12V6zm0 4H3v2h12v-2zM3 16h8v-2H3v2zM17 6v8.18c-.31-.11-.65-.18-1-.18-1.66 0-3 1.34-3 3s1.34 3 3 3 3-1.34 3-3V8h3V6h-5z"/>
        </svg>
        <span>Playlist</span>
      </button>

      <button class="nav-btn" data-tab="youtube">
        <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
          <path d="M21.58 7.19a2.75 2.75 0 0 0-1.94-1.94C17.93 4.8 12 4.8 12 4.8s-5.93 0-7.64.45A2.75 2.75 0 0 0 2.42 7.19 28.6 28.6 0 0 0 2 12a28.6 28.6 0 0 0 .42 4.81 2.75 2.75 0 0 0 1.94 1.94c1.71.45 7.64.45 7.64.45s5.93 0 7.64-.45a2.75 2.75 0 0 0 1.94-1.94A28.6 28.6 0 0 0 22 12a28.6 28.6 0 0 0-.42-4.81zM10 15V9l5.2 3L10 15z"/>
        </svg>
        <span>YouTube</span>
      </button>

      <button class="nav-btn" data-tab="sync">
        <svg width="20" height="20" viewBox="0 0 24 24" fill="currentColor">
          <path d="M12 4V1L8 5l4 4V6c3.31 0 6 2.69 6 6 0 1.01-.25 1.97-.7 2.8l1.46 1.46A7.93 7.93 0 0 0 20 12c0-4.42-3.58-8-8-8zm0 14c-3.31 0-6-2.69-6-6 0-1.01.25-1.97.7-2.8L5.24 7.74A7.93 7.93 0 0 0 4 12c0 4.42 3.58 8 8 8v3l4-4-4-4v3z"/>
        </svg>
        <span>Đồng bộ PC ↔ Mobile</span>
      </button>

      <div class="sidebar-footer">
        <div><span class="status-dot"></span>Máy chủ LAN đang bật</div>
        <div id="sidebarCount" style="margin-top:4px;">0 bài hát</div>
      </div>
    </aside>

    <!-- Main Area -->
    <main class="main-area">
      <!-- Library View -->
      <section id="view-library" class="view active">
        <div class="page-header">
          <h1 class="page-title">Thư viện nhạc</h1>
          <div style="display:flex;gap:8px;flex-wrap:wrap;">
            <button class="btn" id="btnPickFolder">Chọn thư mục nhạc</button>
            <button class="btn btn-primary" id="btnScanMusic">Quét thư mục Music</button>
          </div>
        </div>

        <div class="toolbar">
          <div class="search-box">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor">
              <path d="M15.5 14h-.79l-.28-.27A6.47 6.47 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/>
            </svg>
            <input type="text" id="libSearch" placeholder="Tìm bài hát hoặc nghệ sĩ (hỗ trợ không dấu)..." />
          </div>

          <div class="pill-group">
            <button class="pill active" data-filter="all">Tất cả</button>
            <button class="pill" data-filter="fav">Yêu thích</button>
          </div>

          <select id="libSort" class="sort-select">
            <option value="title">Sắp xếp: Tên bài hát</option>
            <option value="artist">Sắp xếp: Nghệ sĩ</option>
            <option value="recent">Sắp xếp: Mới thêm</option>
            <option value="plays">Sắp xếp: Nghe nhiều</option>
          </select>
        </div>

        <div id="songListContainer"></div>
      </section>

      <!-- Playlist View -->
      <section id="view-playlists" class="view">
        <div class="page-header">
          <h1 class="page-title">Playlist</h1>
          <button class="btn btn-primary" id="btnCreatePlaylist">+ Tạo playlist mới</button>
        </div>
        <div id="playlistGrid" class="playlist-grid"></div>
        <div id="playlistDetail"></div>
      </section>

      <!-- YouTube View -->
      <section id="view-youtube" class="view">
        <div class="page-header">
          <h1 class="page-title">Tìm &amp; Tải từ YouTube</h1>
        </div>
        <div class="toolbar">
          <div class="search-box" style="max-width:560px;">
            <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor">
              <path d="M15.5 14h-.79l-.28-.27A6.47 6.47 0 0 0 16 9.5 6.5 6.5 0 1 0 9.5 16c1.61 0 3.09-.59 4.23-1.57l.27.28v.79l5 4.99L20.49 19l-4.99-5zm-6 0C7.01 14 5 11.99 5 9.5S7.01 5 9.5 5 14 7.01 14 9.5 11.99 14 9.5 14z"/>
            </svg>
            <input type="text" id="ytQuery" placeholder="Nhập tên bài hát, ca sĩ hoặc dán link YouTube..." />
          </div>
          <button class="btn btn-primary" id="btnYtSearch">Tìm kiếm</button>
        </div>
        <div id="ytResults"></div>
      </section>

      <!-- Sync View -->
      <section id="view-sync" class="view">
        <div class="page-header">
          <h1 class="page-title">Đồng bộ PC ↔ Mobile</h1>
          <span class="pill" style="background:rgba(29,185,84,0.18);color:#1ed760;">
            <span class="status-dot"></span>Máy chủ đang bật
          </span>
        </div>

        <div class="sync-grid">
          <div class="card">
            <h3>Mã PIN kết nối</h3>
            <div style="color:var(--text-muted);font-size:13px;">Nhập mã PIN này trên điện thoại Android để ghép đôi:</div>
            <div id="syncPin" class="pin-display">------</div>
            <div style="display:flex;gap:8px;flex-wrap:wrap;">
              <button class="btn btn-primary" id="btnCopyPin">Sao chép PIN</button>
              <button class="btn" id="btnRegenPin">Đổi PIN mới</button>
            </div>
          </div>

          <div class="card">
            <h3>Địa chỉ Wi-Fi / LAN</h3>
            <div id="syncIps"></div>
            <div style="margin-top:8px;color:var(--text-muted);font-size:13px;">
              Cổng kết nối: <strong id="syncPort" style="color:#fff;">45890</strong>
            </div>
            <div style="margin-top:4px;color:var(--text-dim);font-size:12px;">
              Thư mục dữ liệu: <span id="syncDir"></span>
            </div>
          </div>
        </div>

        <div class="card" style="margin-bottom:16px;">
          <h3>Hướng dẫn kết nối nhanh (3 bước)</h3>
          <ol class="steps">
            <li>Kết nối máy tính và điện thoại Android vào <strong>cùng một mạng Wi-Fi</strong>.</li>
            <li>Mở app <strong>Music Player</strong> trên Android, chọn mục <strong>Đồng bộ Wi-Fi / LAN</strong>.</li>
            <li>Bấm quét tự động (hoặc nhập <strong>Địa chỉ IP + Cổng + Mã PIN</strong> ở trên) rồi chọn chiều đồng bộ.</li>
          </ol>
        </div>

        <div class="card">
          <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;">
            <h3 style="margin:0;">Nhật ký đồng bộ</h3>
            <button class="btn btn-sm" id="btnRefreshSync">Làm mới</button>
          </div>
          <div id="syncLogs" class="sync-logs">Chưa có hoạt động đồng bộ nào.</div>
        </div>
      </section>
    </main>

    <!-- Karaoke Lyrics Panel -->
    <aside id="lyricsPanel" class="lyrics-panel">
      <div class="lyrics-header">
        <div style="min-width:0;">
          <div style="font-weight:700;font-size:15px;">Lời bài hát Karaoke</div>
          <div id="lyricsSongTitle" style="font-size:12px;color:var(--text-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">Chưa chọn bài</div>
        </div>
        <div style="display:flex;gap:4px;">
          <button class="btn btn-sm" id="btnToggleLyricsEdit">Sửa lời</button>
          <button class="icon-btn" id="btnCloseLyrics" title="Đóng">✕</button>
        </div>
      </div>
      <div id="lyricsBody" class="lyrics-body">
        <div style="color:var(--text-muted);">Chọn một bài hát để xem lời Karaoke.</div>
      </div>
    </aside>

    <!-- Bottom Player Bar -->
    <footer class="player-bar">
      <div class="now-playing">
        <div class="cover-box" id="playerCover">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="#7a7a7a"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>
        </div>
        <div class="song-meta" style="flex:1;">
          <div class="song-title" id="playerTitle">Chưa phát bài nào</div>
          <div class="song-sub" id="playerArtist">Chọn bài hát từ thư viện</div>
        </div>
        <button class="icon-btn" id="btnPlayerFav" title="Yêu thích">♡</button>
      </div>

      <div class="player-center">
        <div class="controls">
          <button class="icon-btn" id="btnShuffle" title="Xáo trộn">⇄</button>
          <button class="icon-btn" id="btnPrev" title="Bài trước">⏮</button>
          <button class="play-btn" id="btnPlayPause" title="Phát / Tạm dừng (Space)">▶</button>
          <button class="icon-btn" id="btnNext" title="Bài tiếp">⏭</button>
          <button class="icon-btn" id="btnRepeat" title="Lặp lại">↻</button>
        </div>
        <div class="seek-row">
          <span id="timeCurrent">0:00</span>
          <input type="range" id="seekBar" min="0" max="100" value="0" step="0.1" />
          <span id="timeTotal">0:00</span>
        </div>
      </div>

      <div class="player-right">
        <select id="speedSelect" class="sort-select" title="Tốc độ phát">
          <option value="0.75">0.75x</option>
          <option value="1" selected>1.0x</option>
          <option value="1.25">1.25x</option>
          <option value="1.5">1.5x</option>
        </select>
        <button class="btn btn-sm" id="btnToggleLyrics">Lời Karaoke</button>
        <button class="icon-btn" id="btnMute" title="Tắt tiếng">🔊</button>
        <input type="range" id="volumeBar" class="vol-slider" min="0" max="1" step="0.02" value="1" />
      </div>
    </footer>
  </div>

  <!-- Modal -->
  <div id="modalBackdrop" class="modal-backdrop">
    <div class="modal" id="modalBox"></div>
  </div>

  <div id="toast" class="toast"></div>
  <audio id="audioEl" preload="metadata"></audio>

  <script>
    const state = {
      songs: [],
      playlists: [],
      deviceName: '',
      ips: [],
      port: 45890,
      pin: '',
      syncLogs: [],
      musicDir: '',
      activeTab: 'library',
      filter: 'all',
      sort: 'title',
      search: '',
      selectedPlaylistId: null,
      queue: [],
      queueIndex: -1,
      shuffle: false,
      repeat: 'off', // off | all | one
      lyricsOpen: false,
      lyricsEdit: false,
      lyricsEntry: null,
      parsedLyrics: [],
      activeLyricIdx: -1,
      ytResults: [],
      ytLoading: false,
      ytError: null,
      ytDownloading: {},
      recordedPlayId: null,
    };

    const audio = document.getElementById('audioEl');
    let syncPollTimer = null;
    let toastTimer = null;

    function escHtml(s) {
      return String(s ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#39;');
    }

    function foldVi(input) {
      return String(input || '')
        .toLowerCase()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .replace(/đ/g, 'd')
        .replace(/\s+/g, ' ')
        .trim();
    }

    function fmtTime(sec) {
      if (!isFinite(sec) || sec < 0) return '0:00';
      const total = Math.floor(sec);
      const m = Math.floor(total / 60);
      const s = String(total % 60).padStart(2, '0');
      return m + ':' + s;
    }

    function showToast(msg) {
      const el = document.getElementById('toast');
      el.textContent = msg;
      el.classList.add('show');
      clearTimeout(toastTimer);
      toastTimer = setTimeout(() => el.classList.remove('show'), 2800);
    }

    async function api(url, opts = {}) {
      const res = await fetch(url, opts);
      let data = {};
      try { data = await res.json(); } catch (_) {}
      if (!res.ok) {
        throw new Error(data.error || ('Lỗi máy chủ (' + res.status + ')'));
      }
      return data;
    }

    async function loadState() {
      const data = await api('/local/state');
      state.songs = data.songs || [];
      state.playlists = data.playlists || [];
      state.deviceName = data.deviceName || '';
      state.ips = data.ips || [];
      state.port = data.port || 45890;
      state.pin = data.pin || '';
      state.syncLogs = data.syncLogs || [];
      state.musicDir = data.musicDir || '';
      document.getElementById('sidebarCount').textContent = state.songs.length + ' bài hát';
      renderAll();
    }

    function currentSong() {
      if (state.queueIndex < 0 || state.queueIndex >= state.queue.length) return null;
      const id = state.queue[state.queueIndex];
      return state.songs.find(s => s.id === id) || null;
    }

    function filteredSongs() {
      const q = foldVi(state.search);
      let list = state.songs.filter(s => {
        if (state.filter === 'fav' && !s.isFavorite) return false;
        if (!q) return true;
        return foldVi(s.title).includes(q) || foldVi(s.artist).includes(q);
      });
      list.sort((a, b) => {
        if (state.sort === 'artist') return a.artist.localeCompare(b.artist, 'vi');
        if (state.sort === 'recent') return (b.addedAtMs || 0) - (a.addedAtMs || 0);
        if (state.sort === 'plays') return (b.playCount || 0) - (a.playCount || 0);
        return a.title.localeCompare(b.title, 'vi');
      });
      return list;
    }

    function songCoverHtml(song) {
      if (song && song.hasArtwork) {
        return '<img src="/local/artwork/' + encodeURIComponent(song.id) + '" alt="" onerror="this.remove()" />';
      }
      return '<svg width="20" height="20" viewBox="0 0 24 24" fill="#7a7a7a"><path d="M12 3v10.55A4 4 0 1 0 14 17V7h4V3h-6z"/></svg>';
    }

    function renderSongRow(song, index, listIds, extraBtnHtml = '') {
      const active = currentSong()?.id === song.id;
      const favClass = song.isFavorite ? 'fav' : '';
      const favChar = song.isFavorite ? '♥' : '♡';
      return `
        <div class="song-row ${active ? 'playing' : ''}" data-song-id="${escHtml(song.id)}" data-idx="${index}">
          <div class="cover-box">${songCoverHtml(song)}</div>
          <div class="song-meta">
            <div class="song-title">${escHtml(song.title)}</div>
            <div class="song-sub">${escHtml(song.artist)}${song.playCount ? ' · ' + song.playCount + ' lượt nghe' : ''}</div>
          </div>
          <div class="row-actions">
            <button class="icon-btn ${favClass}" data-action="fav" title="Yêu thích">${favChar}</button>
            <button class="icon-btn" data-action="addpl" title="Thêm vào playlist">＋</button>
            <button class="icon-btn" data-action="lyrics" title="Lời Karaoke">🎤</button>
            ${extraBtnHtml}
            <button class="icon-btn danger" data-action="del" title="Xoá khỏi thư viện">🗑</button>
          </div>
        </div>
      `;
    }

    function renderLibrary() {
      const container = document.getElementById('songListContainer');
      const list = filteredSongs();
      if (state.songs.length === 0) {
        container.innerHTML = `
          <div class="empty-state">
            <h3>Thư viện chưa có bài hát nào</h3>
            <p>Hãy chọn thư mục chứa nhạc trên máy tính, quét thư mục Music, hoặc tải nhạc từ tab YouTube / Đồng bộ từ điện thoại.</p>
            <button class="btn btn-primary" onclick="document.getElementById('btnPickFolder').click()">Chọn thư mục nhạc ngay</button>
          </div>`;
        return;
      }
      if (list.length === 0) {
        container.innerHTML = '<div class="empty-state"><h3>Không tìm thấy bài hát phù hợp</h3><p>Thử từ khoá khác hoặc chuyển bộ lọc sang Tất cả.</p></div>';
        return;
      }
      const listIds = list.map(s => s.id);
      container.innerHTML = '<div class="song-list">' + list.map((s, i) => renderSongRow(s, i, listIds)).join('') + '</div>';
      bindSongRowEvents(container, listIds);
    }

    function bindSongRowEvents(container, listIds) {
      container.querySelectorAll('.song-row').forEach(row => {
        const songId = row.dataset.songId;
        const idx = Number(row.dataset.idx);
        row.addEventListener('click', (e) => {
          const btn = e.target.closest('button[data-action]');
          if (!btn) {
            playQueue(listIds, idx);
            return;
          }
          e.stopPropagation();
          const act = btn.dataset.action;
          if (act === 'fav') toggleFavorite(songId);
          else if (act === 'addpl') openAddToPlaylistModal(songId);
          else if (act === 'lyrics') openLyricsForSong(songId);
          else if (act === 'del') confirmDeleteSong(songId);
          else if (act === 'remove-pl') removeSongFromActivePlaylist(songId);
        });
      });
    }

    function renderPlaylists() {
      const grid = document.getElementById('playlistGrid');
      const detail = document.getElementById('playlistDetail');

      if (state.playlists.length === 0) {
        grid.innerHTML = '';
        detail.innerHTML = '<div class="empty-state"><h3>Chưa có playlist nào</h3><p>Tạo playlist để gom nhóm các bài hát yêu thích của bạn.</p></div>';
        return;
      }

      if (!state.selectedPlaylistId || !state.playlists.some(p => p.id === state.selectedPlaylistId)) {
        state.selectedPlaylistId = state.playlists[0].id;
      }

      grid.innerHTML = state.playlists.map(pl => `
        <div class="pl-card ${pl.id === state.selectedPlaylistId ? 'active' : ''}" data-pl-id="${escHtml(pl.id)}">
          <div class="pl-name">${escHtml(pl.name)}</div>
          <div class="pl-count">${pl.songIds.length} bài hát</div>
        </div>
      `).join('');

      grid.querySelectorAll('.pl-card').forEach(card => {
        card.addEventListener('click', () => {
          state.selectedPlaylistId = card.dataset.plId;
          renderPlaylists();
        });
      });

      const activePl = state.playlists.find(p => p.id === state.selectedPlaylistId);
      if (!activePl) {
        detail.innerHTML = '';
        return;
      }
      const plSongs = activePl.songIds
        .map(id => state.songs.find(s => s.id === id))
        .filter(Boolean);
      const plIds = plSongs.map(s => s.id);

      detail.innerHTML = `
        <div class="card">
          <div class="page-header" style="margin-bottom:12px;">
            <div>
              <h2 style="font-size:20px;">${escHtml(activePl.name)}</h2>
              <div style="color:var(--text-muted);font-size:12px;">${plSongs.length} bài hát</div>
            </div>
            <div style="display:flex;gap:8px;">
              ${plSongs.length ? '<button class="btn btn-primary btn-sm" id="btnPlayPl">Phát tất cả</button>' : ''}
              <button class="btn btn-danger btn-sm" id="btnDeletePl">Xoá playlist</button>
            </div>
          </div>
          <div id="plSongsBox">${plSongs.length
            ? '<div class="song-list">' + plSongs.map((s, i) => renderSongRow(s, i, plIds, '<button class="icon-btn" data-action="remove-pl" title="Gỡ khỏi playlist">－</button>')).join('') + '</div>'
            : '<div style="color:var(--text-muted);padding:12px 0;">Playlist này chưa có bài hát nào. Hãy bấm nút ＋ ở thư viện để thêm bài.</div>'
          }</div>
        </div>
      `;

      const btnPlayPl = document.getElementById('btnPlayPl');
      if (btnPlayPl) btnPlayPl.addEventListener('click', () => playQueue(plIds, 0));
      document.getElementById('btnDeletePl').addEventListener('click', () => confirmDeletePlaylist(activePl));
      bindSongRowEvents(document.getElementById('plSongsBox'), plIds);
    }

    function renderYoutube() {
      const box = document.getElementById('ytResults');
      if (state.ytLoading) {
        box.innerHTML = '<div class="empty-state"><h3>Đang tìm kiếm trên YouTube...</h3><p>Vui lòng chờ trong giây lát.</p></div>';
        return;
      }
      if (state.ytError) {
        box.innerHTML = `<div class="empty-state"><h3>Không tìm được</h3><p>${escHtml(state.ytError)}</p></div>`;
        return;
      }
      if (state.ytResults.length === 0) {
        box.innerHTML = '<div class="empty-state"><h3>Tìm nhạc trên YouTube</h3><p>Nhập từ khoá để tìm kiếm và tải âm thanh trực tiếp vào thư viện PC.</p></div>';
        return;
      }

      box.innerHTML = '<div class="yt-list">' + state.ytResults.map(v => {
        const busy = !!state.ytDownloading[v.id];
        const exists = state.songs.some(s => s.id === v.id);
        return `
          <div class="yt-card">
            <img class="yt-thumb" src="${escHtml(v.thumbnailUrl)}" alt="" />
            <div class="song-meta">
              <div class="song-title">${escHtml(v.title)}</div>
              <div class="song-sub">${escHtml(v.author)} · ${escHtml(v.durationLabel || '')}</div>
            </div>
            <button class="btn ${exists ? '' : 'btn-primary'} btn-sm" data-yt-dl="${escHtml(v.id)}" ${busy ? 'disabled' : ''}>
              ${busy ? 'Đang tải...' : (exists ? 'Đã có (Tải lại)' : 'Tải về thư viện')}
            </button>
          </div>
        `;
      }).join('') + '</div>';

      box.querySelectorAll('button[data-yt-dl]').forEach(btn => {
        btn.addEventListener('click', () => downloadYoutubeVideo(btn.dataset.ytDl));
      });
    }

    function renderSync() {
      document.getElementById('syncPin').textContent = state.pin || '------';
      document.getElementById('syncPort').textContent = state.port;
      document.getElementById('syncDir').textContent = state.musicDir;

      const ipsBox = document.getElementById('syncIps');
      if (state.ips.length === 0) {
        ipsBox.innerHTML = '<div style="color:var(--text-muted);font-size:13px;">Chưa phát hiện địa chỉ IP Wi-Fi / LAN.</div>';
      } else {
        ipsBox.innerHTML = state.ips.map(ip => `
          <div class="ip-row">
            <span>${escHtml(ip)}</span>
            <button class="btn btn-sm" data-copy-ip="${escHtml(ip)}">Sao chép</button>
          </div>
        `).join('');
        ipsBox.querySelectorAll('button[data-copy-ip]').forEach(b => {
          b.addEventListener('click', () => copyText(b.dataset.copyIp, 'Đã sao chép IP ' + b.dataset.copyIp));
        });
      }

      const logsEl = document.getElementById('syncLogs');
      if (state.syncLogs.length === 0) {
        logsEl.textContent = 'Chưa có hoạt động đồng bộ nào.';
      } else {
        logsEl.innerHTML = state.syncLogs.map(l => '<div>' + escHtml(l) + '</div>').join('');
        logsEl.scrollTop = logsEl.scrollHeight;
      }
    }

    function renderPlayerBar() {
      const song = currentSong();
      const cover = document.getElementById('playerCover');
      const title = document.getElementById('playerTitle');
      const artist = document.getElementById('playerArtist');
      const favBtn = document.getElementById('btnPlayerFav');

      if (!song) {
        cover.innerHTML = songCoverHtml(null);
        title.textContent = 'Chưa phát bài nào';
        artist.textContent = 'Chọn bài hát từ thư viện';
        favBtn.textContent = '♡';
        favBtn.classList.remove('fav');
      } else {
        cover.innerHTML = songCoverHtml(song);
        title.textContent = song.title;
        artist.textContent = song.artist;
        favBtn.textContent = song.isFavorite ? '♥' : '♡';
        favBtn.classList.toggle('fav', !!song.isFavorite);
      }

      document.getElementById('btnPlayPause').textContent = audio.paused ? '▶' : '⏸';
      document.getElementById('btnShuffle').style.color = state.shuffle ? 'var(--accent)' : '';
      const repBtn = document.getElementById('btnRepeat');
      repBtn.textContent = state.repeat === 'one' ? '↻1' : '↻';
      repBtn.style.color = state.repeat === 'off' ? '' : 'var(--accent)';
    }

    function parseLrcText(raw) {
      const re = /\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]/g;
      const metaRe = /^\[[a-zA-Z]+:.*\]$/;
      const synced = [];
      const plain = [];
      for (const line of String(raw || '').split(/\r?\n/)) {
        const trimmed = line.trim();
        if (!trimmed) continue;
        const matches = [...trimmed.matchAll(re)];
        if (matches.length === 0) {
          if (!metaRe.test(trimmed)) plain.push({ text: trimmed, timeMs: null });
          continue;
        }
        const text = trimmed.replace(re, '').trim();
        if (!text) continue;
        for (const m of matches) {
          const min = Number(m[1]);
          const sec = Number(m[2]);
          const frac = m[3] ? Number(m[3].padEnd(3, '0').slice(0, 3)) : 0;
          synced.push({ text, timeMs: min * 60000 + sec * 1000 + frac });
        }
      }
      if (synced.length > 0) {
        synced.sort((a, b) => a.timeMs - b.timeMs);
        return synced;
      }
      return plain;
    }

    async function loadLyricsForSong(songId) {
      const song = state.songs.find(s => s.id === songId);
      document.getElementById('lyricsSongTitle').textContent = song ? (song.title + ' – ' + song.artist) : '';
      if (!songId) {
        state.lyricsEntry = null;
        state.parsedLyrics = [];
        renderLyricsPanel();
        return;
      }
      try {
        const res = await api('/local/lyrics/' + encodeURIComponent(songId));
        state.lyricsEntry = res.lyrics || null;
        state.parsedLyrics = state.lyricsEntry ? parseLrcText(state.lyricsEntry.raw) : [];
        state.activeLyricIdx = -1;
        renderLyricsPanel();
      } catch (e) {
        showToast(e.message);
      }
    }

    function renderLyricsPanel() {
      const panel = document.getElementById('lyricsPanel');
      panel.classList.toggle('open', state.lyricsOpen);
      if (!state.lyricsOpen) return;

      const body = document.getElementById('lyricsBody');
      const song = currentSong();
      document.getElementById('btnToggleLyricsEdit').textContent = state.lyricsEdit ? 'Xem Karaoke' : 'Sửa lời';

      if (!song) {
        body.innerHTML = '<div style="color:var(--text-muted);">Hãy phát hoặc chọn một bài hát để xem lời Karaoke.</div>';
        return;
      }

      if (state.lyricsEdit) {
        const raw = state.lyricsEntry?.raw || '';
        const offset = state.lyricsEntry?.offsetMs || 0;
        body.innerHTML = `
          <div class="lyrics-editor">
            <div style="font-size:12px;color:var(--text-muted);margin-bottom:6px;">Hỗ trợ định dạng LRC ([mm:ss.xx] Câu hát) hoặc lời thường:</div>
            <textarea id="lyricsRawInput">${escHtml(raw)}</textarea>
            <div style="display:flex;align-items:center;gap:8px;margin-bottom:10px;">
              <label style="font-size:12px;color:var(--text-muted);">Độ lệch (ms):</label>
              <input type="number" id="lyricsOffsetInput" value="${offset}" style="width:90px;padding:6px 8px;background:#0d0d0d;border:1px solid #333;border-radius:6px;" />
            </div>
            <button class="btn btn-primary" id="btnSaveLyrics" style="width:100%;">Lưu lời bài hát</button>
          </div>
        `;
        document.getElementById('btnSaveLyrics').addEventListener('click', saveLyrics);
        return;
      }

      if (state.parsedLyrics.length === 0) {
        body.innerHTML = '<div style="color:var(--text-muted);line-height:1.6;">Chưa có lời cho bài hát này. Bấm <strong>Sửa lời</strong> ở trên để thêm lời Karaoke.</div>';
        return;
      }

      body.innerHTML = state.parsedLyrics.map((line, i) => `
        <div class="lyric-line ${i === state.activeLyricIdx ? 'active' : ''}" data-lidx="${i}">
          ${escHtml(line.text)}
        </div>
      `).join('');

      body.querySelectorAll('.lyric-line').forEach(el => {
        el.addEventListener('click', () => {
          const line = state.parsedLyrics[Number(el.dataset.lidx)];
          if (line && line.timeMs != null && isFinite(audio.duration)) {
            audio.currentTime = Math.max(0, (line.timeMs - (state.lyricsEntry?.offsetMs || 0)) / 1000);
          }
        });
      });
    }

    function updateActiveLyric() {
      if (!state.lyricsOpen || state.lyricsEdit || state.parsedLyrics.length === 0) return;
      const offset = state.lyricsEntry?.offsetMs || 0;
      const curMs = audio.currentTime * 1000 + offset;
      let nextIdx = -1;
      for (let i = 0; i < state.parsedLyrics.length; i++) {
        const t = state.parsedLyrics[i].timeMs;
        if (t == null) continue;
        if (t <= curMs) nextIdx = i;
        else break;
      }
      if (nextIdx === state.activeLyricIdx) return;
      state.activeLyricIdx = nextIdx;
      const body = document.getElementById('lyricsBody');
      body.querySelectorAll('.lyric-line').forEach((el, i) => {
        const isAct = i === nextIdx;
        el.classList.toggle('active', isAct);
        if (isAct) el.scrollIntoView({ block: 'center', behavior: 'smooth' });
      });
    }

    async function saveLyrics() {
      const song = currentSong();
      if (!song) return;
      const raw = document.getElementById('lyricsRawInput').value;
      const offsetMs = Number(document.getElementById('lyricsOffsetInput').value) || 0;
      try {
        const res = await api('/local/lyrics/' + encodeURIComponent(song.id), {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ raw, offsetMs, useSynced: true, source: 'manual' }),
        });
        state.lyricsEntry = res.lyrics;
        state.parsedLyrics = parseLrcText(raw);
        state.lyricsEdit = false;
        state.activeLyricIdx = -1;
        renderLyricsPanel();
        showToast('Đã lưu lời bài hát');
      } catch (e) {
        showToast(e.message);
      }
    }

    function renderAll() {
      renderLibrary();
      renderPlaylists();
      renderYoutube();
      renderSync();
      renderPlayerBar();
      renderLyricsPanel();
    }

    async function playQueue(ids, index) {
      if (!ids || ids.length === 0 || index < 0 || index >= ids.length) return;
      state.queue = [...ids];
      state.queueIndex = index;
      const song = currentSong();
      if (!song) return;

      state.recordedPlayId = null;
      audio.src = '/local/audio/' + encodeURIComponent(song.id);
      audio.playbackRate = Number(document.getElementById('speedSelect').value) || 1;
      try {
        await audio.play();
      } catch (e) {
        showToast('Không thể phát bài hát này');
      }
      renderAll();
      if (state.lyricsOpen) loadLyricsForSong(song.id);
    }

    function playNext(fromEnded = false) {
      if (state.queue.length === 0) return;
      if (fromEnded && state.repeat === 'one') {
        audio.currentTime = 0;
        audio.play();
        return;
      }
      if (state.shuffle && state.queue.length > 1) {
        let nextIdx = state.queueIndex;
        while (nextIdx === state.queueIndex) {
          nextIdx = Math.floor(Math.random() * state.queue.length);
        }
        playQueue(state.queue, nextIdx);
        return;
      }
      let next = state.queueIndex + 1;
      if (next >= state.queue.length) {
        if (state.repeat === 'all' || !fromEnded) next = 0;
        else return;
      }
      playQueue(state.queue, next);
    }

    function playPrev() {
      if (state.queue.length === 0) return;
      if (audio.currentTime > 3) {
        audio.currentTime = 0;
        return;
      }
      const prev = (state.queueIndex - 1 + state.queue.length) % state.queue.length;
      playQueue(state.queue, prev);
    }

    async function toggleFavorite(songId) {
      try {
        const res = await api('/local/favorite/' + encodeURIComponent(songId), { method: 'POST' });
        const s = state.songs.find(x => x.id === songId);
        if (s) s.isFavorite = res.isFavorite;
        renderAll();
      } catch (e) {
        showToast(e.message);
      }
    }

    function openModal(html) {
      const box = document.getElementById('modalBox');
      box.innerHTML = html;
      document.getElementById('modalBackdrop').classList.add('open');
    }

    function closeModal() {
      document.getElementById('modalBackdrop').classList.remove('open');
    }

    function confirmDeleteSong(songId) {
      const song = state.songs.find(s => s.id === songId);
      if (!song) return;
      openModal(`
        <h3>Xoá bài hát khỏi thư viện?</h3>
        <p>Bạn có chắc muốn gỡ <strong>${escHtml(song.title)}</strong> khỏi thư viện không?</p>
        <div class="modal-actions">
          <button class="btn" id="mCancel">Huỷ</button>
          <button class="btn btn-danger" id="mConfirm">Xoá bài hát</button>
        </div>
      `);
      document.getElementById('mCancel').onclick = closeModal;
      document.getElementById('mConfirm').onclick = async () => {
        closeModal();
        try {
          await api('/local/song/' + encodeURIComponent(songId), { method: 'DELETE' });
          state.songs = state.songs.filter(s => s.id !== songId);
          state.playlists.forEach(pl => {
            pl.songIds = pl.songIds.filter(id => id !== songId);
          });
          showToast('Đã xoá bài hát khỏi thư viện');
          renderAll();
        } catch (e) {
          showToast(e.message);
        }
      };
    }

    function openCreatePlaylistModal() {
      openModal(`
        <h3>Tạo playlist mới</h3>
        <input type="text" id="mPlName" placeholder="Nhập tên playlist..." autofocus />
        <div class="modal-actions">
          <button class="btn" id="mCancel">Huỷ</button>
          <button class="btn btn-primary" id="mConfirm">Tạo</button>
        </div>
      `);
      const input = document.getElementById('mPlName');
      input.focus();
      document.getElementById('mCancel').onclick = closeModal;
      const submit = async () => {
        const name = input.value.trim();
        if (!name) { showToast('Vui lòng nhập tên playlist'); return; }
        closeModal();
        try {
          const res = await api('/local/playlist', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ name }),
          });
          state.playlists.push(res.playlist);
          state.selectedPlaylistId = res.playlist.id;
          renderPlaylists();
          showToast('Đã tạo playlist "' + res.playlist.name + '"');
        } catch (e) {
          showToast(e.message);
        }
      };
      document.getElementById('mConfirm').onclick = submit;
      input.onkeydown = (e) => { if (e.key === 'Enter') submit(); };
    }

    function confirmDeletePlaylist(pl) {
      openModal(`
        <h3>Xoá playlist?</h3>
        <p>Bạn có chắc muốn xoá playlist <strong>${escHtml(pl.name)}</strong>? Các bài hát trong thư viện vẫn được giữ nguyên.</p>
        <div class="modal-actions">
          <button class="btn" id="mCancel">Huỷ</button>
          <button class="btn btn-danger" id="mConfirm">Xoá playlist</button>
        </div>
      `);
      document.getElementById('mCancel').onclick = closeModal;
      document.getElementById('mConfirm').onclick = async () => {
        closeModal();
        try {
          await api('/local/playlist/' + encodeURIComponent(pl.id), { method: 'DELETE' });
          state.playlists = state.playlists.filter(p => p.id !== pl.id);
          if (state.selectedPlaylistId === pl.id) state.selectedPlaylistId = null;
          renderPlaylists();
          showToast('Đã xoá playlist');
        } catch (e) {
          showToast(e.message);
        }
      };
    }

    function openAddToPlaylistModal(songId) {
      if (state.playlists.length === 0) {
        showToast('Chưa có playlist nào. Hãy tạo playlist trước!');
        return;
      }
      openModal(`
        <h3>Thêm vào playlist</h3>
        <div class="pl-pick-list">
          ${state.playlists.map(pl => `<button class="pl-pick-item" data-pick-pl="${escHtml(pl.id)}">${escHtml(pl.name)} (${pl.songIds.length} bài)</button>`).join('')}
        </div>
        <div class="modal-actions">
          <button class="btn" id="mCancel">Đóng</button>
        </div>
      `);
      document.getElementById('mCancel').onclick = closeModal;
      document.querySelectorAll('.pl-pick-item').forEach(btn => {
        btn.onclick = async () => {
          const plId = btn.dataset.pickPl;
          closeModal();
          try {
            await api('/local/playlist/' + encodeURIComponent(plId) + '/songs', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify({ songId }),
            });
            const pl = state.playlists.find(p => p.id === plId);
            if (pl && !pl.songIds.includes(songId)) pl.songIds.push(songId);
            renderPlaylists();
            showToast('Đã thêm bài hát vào playlist');
          } catch (e) {
            showToast(e.message);
          }
        };
      });
    }

    async function removeSongFromActivePlaylist(songId) {
      const plId = state.selectedPlaylistId;
      if (!plId) return;
      try {
        await api('/local/playlist/' + encodeURIComponent(plId) + '/songs/' + encodeURIComponent(songId), { method: 'DELETE' });
        const pl = state.playlists.find(p => p.id === plId);
        if (pl) pl.songIds = pl.songIds.filter(id => id !== songId);
        renderPlaylists();
        showToast('Đã gỡ bài hát khỏi playlist');
      } catch (e) {
        showToast(e.message);
      }
    }

    async function openLyricsForSong(songId) {
      if (currentSong()?.id !== songId) {
        const list = filteredSongs().map(s => s.id);
        const idx = list.indexOf(songId);
        if (idx >= 0) await playQueue(list, idx);
      }
      state.lyricsOpen = true;
      state.lyricsEdit = false;
      await loadLyricsForSong(songId);
    }

    async function downloadYoutubeVideo(videoId) {
      const video = state.ytResults.find(v => v.id === videoId);
      if (!video) return;
      state.ytDownloading[videoId] = true;
      renderYoutube();
      try {
        const res = await api('/local/youtube/download', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            videoId: video.id,
            title: video.title,
            author: video.author,
            durationMs: video.durationMs,
            thumbnailUrl: video.thumbnailUrl,
          }),
        });
        await loadState();
        showToast('Đã tải xong: ' + (res.song?.title || video.title));
      } catch (e) {
        showToast(e.message);
      } finally {
        delete state.ytDownloading[videoId];
        renderYoutube();
      }
    }

    async function copyText(text, successMsg) {
      try {
        await navigator.clipboard.writeText(text);
        showToast(successMsg);
      } catch (_) {
        showToast('Không thể sao chép tự động, vui lòng bôi đen để chép.');
      }
    }

    function switchTab(tab) {
      state.activeTab = tab;
      document.querySelectorAll('.nav-btn').forEach(b => b.classList.toggle('active', b.dataset.tab === tab));
      document.querySelectorAll('.view').forEach(v => v.classList.toggle('active', v.id === 'view-' + tab));
      clearInterval(syncPollTimer);
      if (tab === 'sync') {
        loadState().catch(() => {});
        syncPollTimer = setInterval(() => {
          if (state.activeTab === 'sync') loadState().catch(() => {});
        }, 4000);
      }
    }

    // Event bindings
    document.querySelectorAll('.nav-btn').forEach(b => {
      b.addEventListener('click', () => switchTab(b.dataset.tab));
    });

    document.getElementById('libSearch').addEventListener('input', (e) => {
      state.search = e.target.value;
      renderLibrary();
    });

    document.querySelectorAll('.pill[data-filter]').forEach(p => {
      p.addEventListener('click', () => {
        state.filter = p.dataset.filter;
        document.querySelectorAll('.pill[data-filter]').forEach(x => x.classList.toggle('active', x === p));
        renderLibrary();
      });
    });

    document.getElementById('libSort').addEventListener('change', (e) => {
      state.sort = e.target.value;
      renderLibrary();
    });

    document.getElementById('btnScanMusic').addEventListener('click', async () => {
      const btn = document.getElementById('btnScanMusic');
      btn.disabled = true;
      try {
        const res = await api('/local/scan', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({}),
        });
        await loadState();
        showToast('Đã quét xong: thêm ' + (res.addedCount || 0) + ' bài mới');
      } catch (e) {
        showToast(e.message);
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById('btnPickFolder').addEventListener('click', async () => {
      const btn = document.getElementById('btnPickFolder');
      btn.disabled = true;
      try {
        const res = await api('/local/pick-folder', { method: 'POST' });
        if (res.cancelled) {
          showToast('Đã huỷ chọn thư mục');
        } else {
          await loadState();
          showToast('Đã quét "' + res.folder + '": thêm ' + (res.addedCount || 0) + ' bài');
        }
      } catch (e) {
        showToast(e.message);
      } finally {
        btn.disabled = false;
      }
    });

    document.getElementById('btnCreatePlaylist').addEventListener('click', openCreatePlaylistModal);

    async function searchYoutube() {
      const q = document.getElementById('ytQuery').value.trim();
      if (!q) { showToast('Vui lòng nhập từ khoá tìm kiếm'); return; }
      state.ytLoading = true;
      state.ytError = null;
      renderYoutube();
      try {
        const res = await api('/local/youtube/search?q=' + encodeURIComponent(q));
        state.ytResults = res.results || [];
      } catch (e) {
        state.ytError = e.message;
        state.ytResults = [];
      } finally {
        state.ytLoading = false;
        renderYoutube();
      }
    }

    document.getElementById('btnYtSearch').addEventListener('click', searchYoutube);
    document.getElementById('ytQuery').addEventListener('keydown', (e) => {
      if (e.key === 'Enter') searchYoutube();
    });

    document.getElementById('btnCopyPin').addEventListener('click', () => {
      copyText(state.pin, 'Đã sao chép mã PIN');
    });

    document.getElementById('btnRegenPin').addEventListener('click', async () => {
      try {
        const res = await api('/local/sync/regenerate-pin', { method: 'POST' });
        state.pin = res.pin;
        renderSync();
        showToast('Đã tạo mã PIN mới');
      } catch (e) {
        showToast(e.message);
      }
    });

    document.getElementById('btnRefreshSync').addEventListener('click', () => loadState().catch(() => {}));

    // Player controls
    document.getElementById('btnPlayPause').addEventListener('click', () => {
      if (!currentSong()) {
        const list = filteredSongs().map(s => s.id);
        if (list.length > 0) playQueue(list, 0);
        return;
      }
      if (audio.paused) audio.play().catch(() => {});
      else audio.pause();
    });

    document.getElementById('btnNext').addEventListener('click', () => playNext(false));
    document.getElementById('btnPrev').addEventListener('click', playPrev);

    document.getElementById('btnShuffle').addEventListener('click', () => {
      state.shuffle = !state.shuffle;
      renderPlayerBar();
    });

    document.getElementById('btnRepeat').addEventListener('click', () => {
      state.repeat = state.repeat === 'off' ? 'all' : (state.repeat === 'all' ? 'one' : 'off');
      renderPlayerBar();
    });

    document.getElementById('btnPlayerFav').addEventListener('click', () => {
      const song = currentSong();
      if (song) toggleFavorite(song.id);
    });

    document.getElementById('speedSelect').addEventListener('change', (e) => {
      audio.playbackRate = Number(e.target.value) || 1;
    });

    document.getElementById('btnMute').addEventListener('click', () => {
      audio.muted = !audio.muted;
      document.getElementById('btnMute').textContent = audio.muted ? '🔇' : '🔊';
    });

    document.getElementById('volumeBar').addEventListener('input', (e) => {
      audio.volume = Number(e.target.value);
      audio.muted = audio.volume === 0;
      document.getElementById('btnMute').textContent = audio.muted ? '🔇' : '🔊';
    });

    document.getElementById('seekBar').addEventListener('input', (e) => {
      if (isFinite(audio.duration) && audio.duration > 0) {
        audio.currentTime = (Number(e.target.value) / 100) * audio.duration;
      }
    });

    document.getElementById('btnToggleLyrics').addEventListener('click', () => {
      state.lyricsOpen = !state.lyricsOpen;
      if (state.lyricsOpen && currentSong()) {
        loadLyricsForSong(currentSong().id);
      } else {
        renderLyricsPanel();
      }
    });

    document.getElementById('btnCloseLyrics').addEventListener('click', () => {
      state.lyricsOpen = false;
      renderLyricsPanel();
    });

    document.getElementById('btnToggleLyricsEdit').addEventListener('click', () => {
      state.lyricsEdit = !state.lyricsEdit;
      renderLyricsPanel();
    });

    document.getElementById('modalBackdrop').addEventListener('click', (e) => {
      if (e.target === e.currentTarget) closeModal();
    });

    // Audio events
    audio.addEventListener('play', renderPlayerBar);
    audio.addEventListener('pause', renderPlayerBar);
    audio.addEventListener('ended', () => playNext(true));
    audio.addEventListener('timeupdate', () => {
      const dur = audio.duration;
      const cur = audio.currentTime;
      document.getElementById('timeCurrent').textContent = fmtTime(cur);
      document.getElementById('timeTotal').textContent = fmtTime(dur);
      if (isFinite(dur) && dur > 0) {
        document.getElementById('seekBar').value = String((cur / dur) * 100);
      }
      const song = currentSong();
      if (song && state.recordedPlayId !== song.id && cur >= 3) {
        state.recordedPlayId = song.id;
        api('/local/play/' + encodeURIComponent(song.id), { method: 'POST' })
          .then(res => { song.playCount = res.playCount; })
          .catch(() => {});
      }
      updateActiveLyric();
    });

    // Keyboard shortcuts
    document.addEventListener('keydown', (e) => {
      const tag = document.activeElement?.tagName;
      if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return;
      if (e.code === 'Space') {
        e.preventDefault();
        document.getElementById('btnPlayPause').click();
      } else if (e.code === 'ArrowLeft') {
        e.preventDefault();
        audio.currentTime = Math.max(0, audio.currentTime - 5);
      } else if (e.code === 'ArrowRight') {
        e.preventDefault();
        if (isFinite(audio.duration)) audio.currentTime = Math.min(audio.duration, audio.currentTime + 5);
      } else if (e.code === 'ArrowUp') {
        e.preventDefault();
        audio.volume = Math.min(1, audio.volume + 0.05);
        document.getElementById('volumeBar').value = String(audio.volume);
      } else if (e.code === 'ArrowDown') {
        e.preventDefault();
        audio.volume = Math.max(0, audio.volume - 0.05);
        document.getElementById('volumeBar').value = String(audio.volume);
      }
    });

    loadState().catch(e => showToast('Không tải được thư viện: ' + e.message));
  </script>
</body>
</html>
''';
