import Foundation

enum CheatCategory: String, CaseIterable, Identifiable, Hashable {
    case linux
    case file
    case git
    case docker
    case sql
    case package
    case network

    var id: String { rawValue }

    var titleJA: String {
        switch self {
        case .linux: "Linux基本"
        case .file: "ファイル・圧縮・権限"
        case .git: "Git"
        case .docker: "Docker"
        case .sql: "SQL"
        case .package: "パッケージ管理"
        case .network: "SSH・ネットワーク・プロセス"
        }
    }

    var titleEN: String {
        switch self {
        case .linux: "Linux Basics"
        case .file: "Files, Archives & Permissions"
        case .git: "Git"
        case .docker: "Docker"
        case .sql: "SQL"
        case .package: "Package Management"
        case .network: "SSH, Network & Processes"
        }
    }

    func title(isJapanese: Bool) -> String {
        isJapanese ? titleJA : titleEN
    }

    // Google検索で前に付けるキーワード
    var searchKeyword: String {
        switch self {
        case .git: "git"
        case .docker: "docker"
        case .sql: "sql"
        case .linux, .file, .package, .network: "linux"
        }
    }
}

struct CheatItem: Identifiable, Hashable {
    let id: String
    let category: CheatCategory
    let titleJA: String
    let titleEN: String
    let descriptionJA: String
    let descriptionEN: String
    // 既定のコマンド。SQLではSQLite用で、方言で違うものはdialectCommandsに入れる
    let command: String
    let dialectCommands: [String: String]
    let isDangerous: Bool

    init(
        _ id: String,
        _ category: CheatCategory,
        _ titleJA: String,
        _ titleEN: String,
        _ descriptionJA: String,
        _ descriptionEN: String,
        _ command: String,
        dialectCommands: [String: String] = [:],
        dangerous: Bool = false
    ) {
        self.id = id
        self.category = category
        self.titleJA = titleJA
        self.titleEN = titleEN
        self.descriptionJA = descriptionJA
        self.descriptionEN = descriptionEN
        self.command = command
        self.dialectCommands = dialectCommands
        self.isDangerous = dangerous
    }

    func title(isJapanese: Bool) -> String {
        isJapanese ? titleJA : titleEN
    }

    func description(isJapanese: Bool) -> String {
        isJapanese ? descriptionJA : descriptionEN
    }

    func template(dialect: String) -> String {
        dialectCommands[dialect] ?? command
    }

    var searchText: String {
        ([titleJA, titleEN, descriptionJA, descriptionEN, command] + dialectCommands.values)
            .joined(separator: " ")
            .lowercased()
    }
}

enum CheatSheetData {
    static func item(id: String) -> CheatItem? {
        items.first { $0.id == id }
    }

    static let items: [CheatItem] = [
        // Linux基本
        CheatItem("linux-pwd", .linux, "現在地を確認する", "Show current folder",
                  "今いるフォルダの場所を表示します。", "Shows the path of the current folder.",
                  "pwd"),
        CheatItem("linux-ls", .linux, "一覧を見る", "List files",
                  "ファイルとフォルダの一覧を表示します。", "Lists files and folders, including hidden ones.",
                  "ls -la {{フォルダ:.}}"),
        CheatItem("linux-cd", .linux, "フォルダを移動する", "Change folder",
                  "指定したフォルダへ移動します。", "Moves into the given folder.",
                  "cd {{フォルダ}}"),
        CheatItem("linux-cd-home", .linux, "ホームへ戻る", "Go home",
                  "ホームフォルダへ戻ります。", "Returns to your home folder.",
                  "cd ~"),
        CheatItem("linux-cd-up", .linux, "1つ上へ戻る", "Go up one level",
                  "1つ上のフォルダへ戻ります。", "Moves up to the parent folder.",
                  "cd .."),
        CheatItem("linux-mkdir", .linux, "フォルダを作る", "Create a folder",
                  "新しいフォルダを作ります。途中のフォルダもまとめて作れます。",
                  "Creates a new folder, including any missing parents.",
                  "mkdir -p {{フォルダ名}}"),
        CheatItem("linux-touch", .linux, "空ファイルを作る", "Create an empty file",
                  "中身が空のファイルを作ります。", "Creates an empty file.",
                  "touch {{ファイル名}}"),
        CheatItem("linux-cp", .linux, "コピーする", "Copy",
                  "ファイルやフォルダをコピーします。", "Copies a file or folder.",
                  "cp -r {{コピー元}} {{コピー先}}"),
        CheatItem("linux-mv", .linux, "移動・名前変更する", "Move or rename",
                  "移動と名前の変更の両方に使えます。", "Moves a file or folder, or renames it.",
                  "mv {{移動元}} {{移動先}}"),
        CheatItem("linux-rm", .linux, "削除する", "Delete",
                  "ファイルやフォルダを削除します。元に戻せません。",
                  "Deletes a file or folder. This cannot be undone.",
                  "rm -rf {{対象}}", dangerous: true),
        CheatItem("linux-cat", .linux, "中身を見る", "View file contents",
                  "ファイルの中身をそのまま表示します。", "Prints the contents of a file.",
                  "cat {{ファイル}}"),
        CheatItem("linux-grep", .linux, "文字列を検索する", "Search text",
                  "フォルダの中から文字列を含む行を探します。",
                  "Searches for lines containing the text, recursively.",
                  "grep -rn \"{{検索文字列}}\" {{フォルダ:.}}"),
        CheatItem("linux-find", .linux, "ファイルを探す", "Find files",
                  "名前のパターンに合うファイルを探します。",
                  "Finds files whose names match the pattern.",
                  "find {{フォルダ:.}} -name \"{{名前のパターン:*.txt}}\""),
        CheatItem("linux-du", .linux, "容量を確認する", "Check disk usage",
                  "ファイルやフォルダの容量を表示します。",
                  "Shows how much space a file or folder uses.",
                  "du -sh {{対象:.}}"),
        CheatItem("linux-history", .linux, "履歴を見る", "Show command history",
                  "これまでに実行したコマンドの一覧を表示します。",
                  "Shows the commands you have run before.",
                  "history"),
        CheatItem("linux-clear", .linux, "画面を消す", "Clear the screen",
                  "画面の表示をきれいにします。", "Clears the terminal screen.",
                  "clear"),
        CheatItem("linux-exit", .linux, "終了する", "Exit the shell",
                  "シェルや接続を終了します。", "Ends the shell or the current connection.",
                  "exit"),
        CheatItem("linux-man", .linux, "ヘルプを見る", "Read the manual",
                  "コマンドの説明書を表示します。qキーで戻ります。",
                  "Shows the manual page for a command. Press q to quit.",
                  "man {{コマンド}}"),

        // ファイル・圧縮・権限
        CheatItem("file-zip", .file, "zipにする", "Create a zip archive",
                  "ファイルやフォルダをzipにまとめます。",
                  "Compresses a file or folder into a zip archive.",
                  "zip -r {{名前}}.zip {{対象}}"),
        CheatItem("file-unzip", .file, "zipを展開する", "Extract a zip archive",
                  "zipファイルの中身を取り出します。", "Extracts the contents of a zip file.",
                  "unzip {{ファイル}}"),
        CheatItem("file-tar-create", .file, "tar.gzにする", "Create a tar.gz archive",
                  "ファイルやフォルダをtar.gzにまとめます。",
                  "Compresses a file or folder into a tar.gz archive.",
                  "tar -czf {{名前}}.tar.gz {{対象}}"),
        CheatItem("file-tar-extract", .file, "tar.gzを展開する", "Extract a tar.gz archive",
                  "tar.gzファイルの中身を取り出します。",
                  "Extracts the contents of a tar.gz file.",
                  "tar -xzf {{ファイル}}"),
        CheatItem("file-chmod-x", .file, "実行できるようにする", "Make a file executable",
                  "ファイルに実行する権限を付けます。スクリプトを動かす前に使います。",
                  "Adds execute permission, e.g. before running a script.",
                  "chmod +x {{ファイル}}"),
        CheatItem("file-ls-l", .file, "権限を確認する", "Check permissions",
                  "権限や所有者、サイズなどの詳しい情報を表示します。",
                  "Shows permissions, owner, size and other details.",
                  "ls -l {{ファイル}}"),
        CheatItem("file-ln", .file, "リンクを作る", "Create a symbolic link",
                  "ファイルやフォルダへのショートカットのようなリンクを作ります。",
                  "Creates a shortcut-like link to a file or folder.",
                  "ln -s {{リンク先}} {{リンク名}}"),
        CheatItem("file-curl-download", .file, "ダウンロードする", "Download a file",
                  "URLのファイルを今のフォルダに保存します。",
                  "Downloads the file at the URL into the current folder.",
                  "curl -LO {{URL}}"),
        CheatItem("file-vim-open", .file, "エディタで開く", "Open in an editor",
                  "vimでファイルを開いて編集します。", "Opens a file for editing in vim.",
                  "vim {{ファイル}}"),
        CheatItem("file-vim-quit", .file, "vimを終了する", "Quit vim",
                  "Escキーを押してから入力します。保存して終了するときは :wq です。",
                  "Type this after pressing Esc. Use :wq to save and quit.",
                  ":q!"),

        // Git
        CheatItem("git-config", .git, "名前とメールを設定する", "Set your name and email",
                  "コミットに記録される名前とメールアドレスを設定します。最初に1回だけ行います。",
                  "Sets the name and email recorded in commits. Do this once at the start.",
                  "git config --global user.name \"{{名前}}\"\ngit config --global user.email \"{{メールアドレス}}\""),
        CheatItem("git-init", .git, "リポジトリを作る", "Create a repository",
                  "今のフォルダをGitで管理できるようにします。",
                  "Starts tracking the current folder with Git.",
                  "git init"),
        CheatItem("git-clone", .git, "クローンする", "Clone a repository",
                  "リモートのリポジトリを手元にコピーします。",
                  "Copies a remote repository to your machine.",
                  "git clone {{リポジトリURL}}"),
        CheatItem("git-status", .git, "状態を見る", "Check status",
                  "変更されたファイルや現在のブランチを表示します。",
                  "Shows changed files and the current branch.",
                  "git status"),
        CheatItem("git-add", .git, "追加する", "Stage changes",
                  "コミットに含める変更を選んで追加します。「.」で全部追加できます。",
                  "Stages changes for the next commit. Use \".\" for everything.",
                  "git add {{ファイル:.}}"),
        CheatItem("git-commit", .git, "コミットする", "Commit",
                  "追加した変更をメッセージ付きで記録します。",
                  "Records the staged changes with a message.",
                  "git commit -m \"{{メッセージ}}\""),
        CheatItem("git-push", .git, "プッシュする", "Push",
                  "手元のコミットをリモートへ送ります。",
                  "Sends your commits to the remote repository.",
                  "git push"),
        CheatItem("git-pull", .git, "プルする", "Pull",
                  "リモートの最新の変更を手元に取り込みます。",
                  "Brings the latest remote changes into your copy.",
                  "git pull"),
        CheatItem("git-branch-create", .git, "ブランチを作る", "Create a branch",
                  "新しいブランチを作って、そのまま切り替えます。",
                  "Creates a new branch and switches to it.",
                  "git switch -c {{ブランチ名}}"),
        CheatItem("git-branch-switch", .git, "ブランチを切り替える", "Switch branch",
                  "作業するブランチを切り替えます。", "Switches the branch you are working on.",
                  "git switch {{ブランチ名}}"),
        CheatItem("git-log", .git, "履歴を見る", "Show history",
                  "コミットの履歴を1行ずつ表示します。",
                  "Shows the commit history, one commit per line.",
                  "git log --oneline"),
        CheatItem("git-diff", .git, "差分を見る", "Show differences",
                  "まだ追加していない変更の内容を表示します。",
                  "Shows changes that are not staged yet.",
                  "git diff"),
        CheatItem("git-remote", .git, "リモートを確認する", "Check remotes",
                  "接続先のリモートリポジトリのURLを表示します。",
                  "Shows the URLs of the connected remote repositories.",
                  "git remote -v"),
        CheatItem("git-stash", .git, "一時退避する", "Stash changes",
                  "変更を一時的にしまって作業を中断できます。戻すときは git stash pop です。",
                  "Sets your changes aside temporarily. Restore them with git stash pop.",
                  "git stash"),
        CheatItem("git-reset-soft", .git, "直前のコミットを取り消す", "Undo the last commit",
                  "直前のコミットだけを取り消し、変更は手元に残します。",
                  "Undoes the last commit but keeps the changes.",
                  "git reset --soft HEAD~1", dangerous: true),
        CheatItem("git-restore", .git, "変更を取り消す", "Discard changes",
                  "ファイルの変更を捨てて、最後のコミットの状態に戻します。",
                  "Discards changes to a file and restores the last committed state.",
                  "git restore {{ファイル}}", dangerous: true),

        // Docker
        CheatItem("docker-version", .docker, "バージョンを確認する", "Check the version",
                  "インストールされているDockerのバージョンを表示します。",
                  "Shows the installed Docker version.",
                  "docker --version"),
        CheatItem("docker-ps", .docker, "起動中を見る", "List running containers",
                  "今動いているコンテナの一覧を表示します。",
                  "Lists the containers that are currently running.",
                  "docker ps"),
        CheatItem("docker-ps-all", .docker, "全部見る", "List all containers",
                  "止まっているものも含めて全部のコンテナを表示します。",
                  "Lists all containers, including stopped ones.",
                  "docker ps -a"),
        CheatItem("docker-images", .docker, "イメージを見る", "List images",
                  "手元にあるイメージの一覧を表示します。",
                  "Lists the images stored on this machine.",
                  "docker images"),
        CheatItem("docker-pull", .docker, "取得する", "Pull an image",
                  "イメージをレジストリからダウンロードします。",
                  "Downloads an image from a registry.",
                  "docker pull {{イメージ名}}"),
        CheatItem("docker-run", .docker, "起動する", "Run a container",
                  "イメージからコンテナを起動して中に入ります。",
                  "Starts a container from an image and opens a shell in it.",
                  "docker run -it {{イメージ名}} {{コマンド:sh}}"),
        CheatItem("docker-run-detached", .docker, "バックグラウンドで起動する", "Run in the background",
                  "名前を付けて、裏側で動き続けるコンテナを起動します。",
                  "Starts a named container that keeps running in the background.",
                  "docker run -d --name {{名前}} {{イメージ名}}"),
        CheatItem("docker-exec", .docker, "中に入る", "Open a shell inside",
                  "動いているコンテナの中でシェルを開きます。",
                  "Opens a shell inside a running container.",
                  "docker exec -it {{コンテナ名}} sh"),
        CheatItem("docker-logs", .docker, "ログを見る", "Follow logs",
                  "コンテナのログを表示し続けます。Ctrl+Cで止まります。",
                  "Streams the container logs. Press Ctrl+C to stop.",
                  "docker logs -f {{コンテナ名}}"),
        CheatItem("docker-stop", .docker, "止める", "Stop a container",
                  "動いているコンテナを止めます。", "Stops a running container.",
                  "docker stop {{コンテナ名}}"),
        CheatItem("docker-restart", .docker, "再起動する", "Restart a container",
                  "コンテナを止めて、もう一度起動します。",
                  "Stops a container and starts it again.",
                  "docker restart {{コンテナ名}}"),
        CheatItem("docker-rm", .docker, "削除する", "Remove a container",
                  "コンテナを削除します。動いていても強制的に消えます。",
                  "Removes a container, even if it is still running.",
                  "docker rm -f {{コンテナ名}}", dangerous: true),
        CheatItem("docker-compose-up", .docker, "Composeで起動する", "Start with Compose",
                  "composeファイルに書かれたサービスをまとめて起動します。",
                  "Starts all services defined in the compose file.",
                  "docker compose up -d"),
        CheatItem("docker-compose-down", .docker, "Composeを止める", "Stop Compose services",
                  "Composeで起動したサービスをまとめて止めて片付けます。",
                  "Stops and removes the services started with Compose.",
                  "docker compose down"),
        CheatItem("docker-system-df", .docker, "容量を確認する", "Check disk usage",
                  "イメージやコンテナが使っている容量を表示します。",
                  "Shows how much space images and containers use.",
                  "docker system df"),

        // SQL
        CheatItem("sql-select", .sql, "取得する", "Select rows",
                  "テーブルの全ての列と行を取得します。",
                  "Fetches all columns and rows from a table.",
                  "SELECT * FROM {{テーブル}};"),
        CheatItem("sql-where", .sql, "条件で絞る", "Filter with a condition",
                  "条件に合う行だけを取得します。例: id = 1",
                  "Fetches only the rows matching the condition, e.g. id = 1.",
                  "SELECT * FROM {{テーブル}} WHERE {{条件}};"),
        CheatItem("sql-order", .sql, "並べ替える", "Sort rows",
                  "指定した列の順に並べ替えます。ASCは昇順、DESCは降順です。",
                  "Sorts by the given column. ASC is ascending, DESC is descending.",
                  "SELECT * FROM {{テーブル}} ORDER BY {{列}} {{向き:ASC}};"),
        CheatItem("sql-limit", .sql, "件数を制限する", "Limit the number of rows",
                  "取得する行数の上限を決めます。",
                  "Caps how many rows are returned.",
                  "SELECT * FROM {{テーブル}} LIMIT {{件数:10}};"),
        CheatItem("sql-join", .sql, "結合する", "Join tables",
                  "2つのテーブルを、対応する列でつなげて取得します。",
                  "Combines two tables through matching columns.",
                  "SELECT * FROM {{テーブル1}} JOIN {{テーブル2}} ON {{テーブル1}}.{{列}} = {{テーブル2}}.{{列}};"),
        CheatItem("sql-group", .sql, "集計する", "Group and count",
                  "列の値ごとにまとめて、件数を数えます。",
                  "Groups rows by a column value and counts them.",
                  "SELECT {{列}}, COUNT(*) FROM {{テーブル}} GROUP BY {{列}};"),
        CheatItem("sql-insert", .sql, "追加する", "Insert a row",
                  "テーブルに新しい行を追加します。文字列は '...' で囲みます。",
                  "Adds a new row to a table. Wrap text values in '...'.",
                  "INSERT INTO {{テーブル}} ({{列}}) VALUES ({{値}});"),
        CheatItem("sql-update", .sql, "更新する", "Update rows",
                  "条件に合う行の値を書き換えます。条件を空にすると全行が対象になります。",
                  "Changes values in rows matching the condition. An empty condition affects every row.",
                  "UPDATE {{テーブル}} SET {{列}} = {{値}} WHERE {{条件}};", dangerous: true),
        CheatItem("sql-delete", .sql, "削除する", "Delete rows",
                  "条件に合う行を削除します。条件を空にすると全行が消えます。",
                  "Deletes rows matching the condition. An empty condition deletes every row.",
                  "DELETE FROM {{テーブル}} WHERE {{条件}};", dangerous: true),
        CheatItem("sql-create-table", .sql, "テーブルを作る", "Create a table",
                  "id列と、もう1列を持つ新しいテーブルを作ります。",
                  "Creates a new table with an id column plus one more column.",
                  "CREATE TABLE {{テーブル}} (id INTEGER PRIMARY KEY, {{列}} TEXT);",
                  dialectCommands: [
                      "mysql": "CREATE TABLE {{テーブル}} (id INT PRIMARY KEY AUTO_INCREMENT, {{列}} VARCHAR(255));",
                      "postgresql": "CREATE TABLE {{テーブル}} (id SERIAL PRIMARY KEY, {{列}} TEXT);",
                  ]),
        CheatItem("sql-add-column", .sql, "列を追加する", "Add a column",
                  "既にあるテーブルに新しい列を足します。",
                  "Adds a new column to an existing table.",
                  "ALTER TABLE {{テーブル}} ADD COLUMN {{列}} TEXT;"),
        CheatItem("sql-drop-table", .sql, "テーブルを消す", "Drop a table",
                  "テーブルそのものを中身ごと削除します。元に戻せません。",
                  "Deletes the whole table including its data. This cannot be undone.",
                  "DROP TABLE {{テーブル}};", dangerous: true),
        CheatItem("sql-create-index", .sql, "索引を作る", "Create an index",
                  "検索を速くするための索引を作ります。",
                  "Creates an index to make searches faster.",
                  "CREATE INDEX idx_{{列}} ON {{テーブル}} ({{列}});"),
        CheatItem("sql-list-tables", .sql, "テーブル一覧を見る", "List tables",
                  "データベースにあるテーブルの一覧を表示します。",
                  "Lists the tables in the database.",
                  ".tables",
                  dialectCommands: [
                      "mysql": "SHOW TABLES;",
                      "postgresql": "\\dt",
                  ]),
        CheatItem("sql-describe", .sql, "構造を見る", "Show table structure",
                  "テーブルの列の名前や型を表示します。",
                  "Shows the column names and types of a table.",
                  "PRAGMA table_info({{テーブル}});",
                  dialectCommands: [
                      "mysql": "DESCRIBE {{テーブル}};",
                      "postgresql": "\\d {{テーブル}}",
                  ]),

        // パッケージ管理
        CheatItem("pkg-apk-add", .package, "apkで入れる", "Install with apk",
                  "Alpine系でパッケージをインストールします。sudoが使えない環境ではsudoを外してください。",
                  "Installs a package on Alpine. Remove sudo if it is not available.",
                  "sudo apk add {{パッケージ名}}"),
        CheatItem("pkg-apk-update", .package, "apkで更新する", "Update with apk",
                  "Alpine系でパッケージ一覧を更新して、全部を最新にします。",
                  "Refreshes the package index and upgrades everything on Alpine.",
                  "sudo apk update && sudo apk upgrade"),
        CheatItem("pkg-apk-search", .package, "apkで探す", "Search with apk",
                  "Alpine系でパッケージを検索します。",
                  "Searches for a package on Alpine.",
                  "apk search {{キーワード}}"),
        CheatItem("pkg-apk-del", .package, "apkで消す", "Remove with apk",
                  "apkで入れたパッケージを削除します（Alpine系）。",
                  "Removes a package installed with apk (Alpine).",
                  "sudo apk del {{パッケージ名}}", dangerous: true),
        CheatItem("pkg-apt-update", .package, "aptで更新する", "Update with apt",
                  "パッケージの一覧を更新して、全部を最新にします（Debian / Ubuntu系）。",
                  "Refreshes the package list and upgrades everything (Debian / Ubuntu).",
                  "sudo apt update && sudo apt upgrade -y"),
        CheatItem("pkg-apt-install", .package, "aptで入れる", "Install with apt",
                  "aptでパッケージをインストールします（Debian / Ubuntu系）。",
                  "Installs a package with apt (Debian / Ubuntu).",
                  "sudo apt install -y {{パッケージ名}}"),
        CheatItem("pkg-apt-remove", .package, "aptで消す", "Remove with apt",
                  "aptで入れたパッケージを削除します（Debian / Ubuntu系）。",
                  "Removes a package installed with apt (Debian / Ubuntu).",
                  "sudo apt remove -y {{パッケージ名}}", dangerous: true),
        CheatItem("pkg-pip-install", .package, "pipで入れる", "Install with pip",
                  "Pythonのライブラリをインストールします。",
                  "Installs a Python library.",
                  "pip install {{パッケージ名}}"),
        CheatItem("pkg-venv", .package, "仮想環境を作る", "Create a virtual environment",
                  "Pythonの仮想環境を作ります。有効化は source .venv/bin/activate です。",
                  "Creates a Python virtual environment. Activate it with source .venv/bin/activate.",
                  "python3 -m venv {{フォルダ名:.venv}}"),
        CheatItem("pkg-npm-install", .package, "npmで入れる", "Install with npm",
                  "Node.jsのパッケージをインストールします。",
                  "Installs a Node.js package.",
                  "npm install {{パッケージ名}}"),
        CheatItem("pkg-npm-run", .package, "npmスクリプトを実行する", "Run an npm script",
                  "package.jsonに書かれたスクリプトを実行します。",
                  "Runs a script defined in package.json.",
                  "npm run {{スクリプト名:dev}}"),
        CheatItem("pkg-which", .package, "コマンドの場所を確認する", "Find a command's location",
                  "コマンドがどこにあるかを表示します。入っているかの確認にも使えます。",
                  "Shows where a command lives, which also tells you if it is installed.",
                  "which {{コマンド}}"),

        // SSH・ネットワーク・プロセス
        CheatItem("net-ssh", .network, "SSHで接続する", "Connect with SSH",
                  "別のコンピュータにSSHでログインします。",
                  "Logs in to another computer over SSH.",
                  "ssh {{ユーザー名}}@{{ホスト}}"),
        CheatItem("net-ssh-port", .network, "ポートを指定して接続する", "Connect on a specific port",
                  "標準の22番以外のポートでSSH接続します。",
                  "Connects over SSH using a port other than the default 22.",
                  "ssh -p {{ポート:22}} {{ユーザー名}}@{{ホスト}}"),
        CheatItem("net-ssh-keygen", .network, "鍵を作る", "Create an SSH key",
                  "SSH接続に使う鍵のペアを作ります。",
                  "Creates a key pair for SSH connections.",
                  "ssh-keygen -t ed25519 -C \"{{メールアドレス}}\""),
        CheatItem("net-ssh-pubkey", .network, "公開鍵を表示する", "Show your public key",
                  "公開鍵の中身を表示します。サーバーに登録するときにコピーします。",
                  "Prints your public key so you can copy it to a server.",
                  "cat ~/.ssh/id_ed25519.pub"),
        CheatItem("net-scp", .network, "ファイルを送る", "Copy a file over SSH",
                  "ファイルをSSH経由で別のコンピュータへ送ります。",
                  "Sends a file to another computer over SSH.",
                  "scp {{ファイル}} {{ユーザー名}}@{{ホスト}}:{{送り先フォルダ:~}}"),
        CheatItem("net-ping", .network, "疎通を確認する", "Check connectivity",
                  "相手に届くかどうかを4回試して確認します。",
                  "Pings the host four times to check it is reachable.",
                  "ping -c 4 {{ホスト:example.com}}"),
        CheatItem("net-curl-head", .network, "URLを確認する", "Check a URL",
                  "URLの応答ヘッダーだけを表示して、状態を確認します。",
                  "Shows only the response headers of a URL to check its status.",
                  "curl -I {{URL:https://example.com}}"),
        CheatItem("net-ss", .network, "待ち受けポートを見る", "List listening ports",
                  "接続を待ち受けているポートの一覧を表示します。",
                  "Lists the ports that are listening for connections.",
                  "ss -tlnp"),
        CheatItem("net-ip", .network, "IPアドレスを見る", "Show IP addresses",
                  "ネットワークインターフェースとIPアドレスを表示します。",
                  "Shows network interfaces and their IP addresses.",
                  "ip addr"),
        CheatItem("net-ps", .network, "プロセスを見る", "List processes",
                  "動いているプロセスの一覧を表示します。",
                  "Lists the running processes.",
                  "ps aux"),
        CheatItem("net-kill", .network, "プロセスを止める", "Stop a process",
                  "プロセスIDを指定してプロセスを終了させます。",
                  "Ends a process by its process ID.",
                  "kill {{プロセスID}}", dangerous: true),
        CheatItem("net-export", .network, "環境変数を設定する", "Set an environment variable",
                  "環境変数を設定して、子プロセスにも引き継がれるようにします。",
                  "Sets an environment variable for this shell and its child processes.",
                  "export {{変数名}}={{値}}"),
        CheatItem("net-echo-env", .network, "環境変数を確認する", "Show an environment variable",
                  "環境変数の中身を表示します。",
                  "Prints the value of an environment variable.",
                  "echo ${{変数名}}"),
    ]
}