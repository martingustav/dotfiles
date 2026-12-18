;; -*- lexical-binding: t; -*-

(setq user-full-name "Martin"
      user-mail-address "me@martingustav.se")

;;; Safeguards
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(defvar my/init-errors nil
  "List of (LABEL . ERROR) for init steps that failed.")

(defmacro my/safely (label &rest body)
  "Run BODY. On error, record it under LABEL and carry on (returns nil)."
  (declare (indent 1))
  (let ((e (make-symbol "err")))
    `(condition-case ,e
	 (progn ,@body)
       (error
	(push (cons ,label ,e) my/init-errors)
	(message "[init] %s failed: %s" ,label (error-message-string ,e))
	nil))))

;; Show a single warning at startup listing everything that failed
(add-hook 'emacs-startup-hook
	  (lambda ()
	    (when my/init-errors
	      (display-warning
	       'init
	       (concat (format "%d init step(s) failed:\n" (length my/init-errors))
		       (mapconcat (lambda (e)
				    (format "  - %s: %s" (car e)
					    (error-message-string (cdr e))))
				  (reverse my/init-errors) "\n"))
	       :warning))))

;;; Performance
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(setq gc-cons-threshold (* 50 1000 1000))
(setq read-process-output-max (* 1024 1024))

;; Skip fontification during input
(setq redisplay-skip-fontification-on-input t)

;; Disable bidirectional text scanning
(setq-default bidi-display-reordering 'left-to-right
	      bidi-paragraph-direction 'left-to-right)
(setq bidi-inhibit-bpa t)

;; Increase large file warning threshold
(setq large-file-warning-threshold 100000000)

;;; Persistence
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Save text entered in minibuffer prompts
(setq history-length 25)
(savehist-mode 1)

;; Persist kill ring across sessions
(setq savehist-additional-variables
      '(search-ring regexp-search-ring kill-ring))

;; Save place in files
(save-place-mode 1)

;; Remember recently edited files
(recentf-mode 1)
;; recentf, savehist and save-place only save on a clean exit
;; (kill-emacs-hook), which a daemon killed by logout/crash never gets.
;; Save them every 5 minutes of idle time too, silently.
(defun my/save-session-state ()
  "Save recentf list, minibuffer history and file places."
  (let ((inhibit-message t)
	(message-log-max nil))
    (when (bound-and-true-p recentf-mode)
      (recentf-save-list))
    (when (bound-and-true-p savehist-mode)
      (savehist-autosave))
    (when (bound-and-true-p save-place-mode)
      (save-place-kill-emacs-hook))))

;; Cancel any previous timer so re-evaluating init.el doesn't stack them.
(defvar my/save-session-state-timer nil)
(when (timerp my/save-session-state-timer)
  (cancel-timer my/save-session-state-timer))
(setq my/save-session-state-timer
      (run-with-idle-timer 300 t #'my/save-session-state))

;;; File Handling
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Make customize-based setting live in the custom.el file
;; ('noerror only covers a missing file, not errors inside it)
(setq custom-file "~/.config/emacs/custom.el")
(my/safely "custom.el"
  (load custom-file 'noerror))

;; Set backup, autosave and lockfiles
;; to live in /tmp
(setq backup-directory-alist
      `((".*" . ,temporary-file-directory))
      auto-save-file-name-transforms
      `((".*" ,temporary-file-directory t))
      lock-file-name-transforms
      `((".*" ,temporary-file-directory t)))

;; Automatically reread files when changed
(setopt auto-revert-avoid-polling t
	auto-revert-interval 5
	auto-revert-check-vc-info t)
(global-auto-revert-mode t)

;; Automatically reload non-file buffers
(setq global-auto-revert-non-file-buffers t)

;; Automatically follow symlinks without prompting
(setq vc-follow-symlinks t)

;; Auto chmod scripts on save
(add-hook 'after-save-hook
	  #'executable-make-buffer-file-executable-if-script-p)

;; Recenter after save-place restores position
(advice-add 'save-place-find-file-hook :after
	    (lambda (&rest _)
	      (when buffer-file-name
		(ignore-errors (recenter)))))

;; Load user-lisp manually if on Emacs older than version 31.1
(when (version< emacs-version "31.1")
  (add-to-list 'load-path (expand-file-name "user-lisp" user-emacs-directory)))

(setq delete-by-moving-to-trash t)

;;; Package Management
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Set package archives
(setq package-archives
      '(("melpa"        . "https://melpa.org/packages/")
	("elpa"         . "https://elpa.gnu.org/packages/")
	("nongnu"       . "https://elpa.nongnu.org/nongnu/")
	("melpa-stable" . "https://stable.melpa.org/packages/")
	("gnu-devel"    . "https://elpa.gnu.org/devel/")
	("nongnu-devel" . "https://elpa.nongnu.org/nongnu-devel/")))

(when (eq system-type 'windows-nt)
  ;; Use a native Windows gpg (Gpg4win) if one is installed, instead of
  ;; the MSYS/Git gpg that mangles c:/ paths.
  (when-let* ((gpg (seq-find #'file-executable-p
			    '("C:/Program Files/GnuPG/bin/gpg.exe"
			      "C:/Program Files (x86)/GnuPG/bin/gpg.exe"))))
    (setq epg-gpg-program gpg)
    (setq package-gnupg-program gpg)))

;; Initialize the package manager
(my/safely "package-initialize"
  (package-initialize))

(setq use-package-always-ensure t
      use-package-verbose t)

(eval-when-compile
  (require 'use-package))

;; Defer packages when not launched in daemon mode
(setq use-package-always-defer (not (daemonp))
      use-package-always-demand (daemonp))

;; Refresh packages when using package-install if last refresh was longer than 24 hours ago
;; Source: https://andreyor.st/posts/2022-07-15-refresh-package-contents-automatically/
(defcustom package-last-refresh-date nil
  "Date and time when package lists have been refreshed.

This variable is then used to check whether
`package-refresh-contents' call is needed before calling
`package-install'. The value of this variable is updated when
`package-refresh-contents' is called.

See `package-refresh-hour-threshold' for the amount of time needed to
trigger a refresh."
  :type 'string
  :group 'package)

(defcustom package-automatic-refresh-threshold 24
  "Amount of hours since last `package-refresh-contents' call
needed to trigger automatic refresh before calling `package-install'."
  :type 'number
  :group 'package)

;; Wrapped so that being offline doesn't block every package-install
(define-advice package-install (:before (&rest _) package-refresh-contents-maybe)
  (my/safely "package-refresh-contents (auto)"
    (when (or (null package-last-refresh-date)
	      (> (/ (float-time
		     (time-subtract
		      (date-to-time (format-time-string "%Y-%m-%dT%H:%M"))
		      (date-to-time package-last-refresh-date)))
		    3600)
		 package-automatic-refresh-threshold))
      (package-refresh-contents))))

(define-advice package-refresh-contents (:after (&rest _) update-package-refresh-date)
  (my/safely "save package-last-refresh-date"
    (customize-save-variable
     'package-last-refresh-date
     (format-time-string "%Y-%m-%dT%H:%M"))))

;; Machine-specific overrides, not tracked in git
(let ((local-file (expand-file-name "local.el" user-emacs-directory)))
  (when (file-exists-p local-file)
    (my/safely "local.el"
      (load local-file))))

;;; System Integration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Set default browser
(if (eq system-type 'windows-nt)
    ;; Use the OS-registered default browser on Windows instead of
    ;; assuming firefox is on PATH
    (setq browse-url-browser-function 'browse-url-default-windows-browser)
  (setq browse-url-browser-function 'browse-url-generic
	browse-url-generic-program "firefox"))

;; Use Emacs minibuffer for GPG pinentry
(setq epa-pinentry-mode 'loopback
      epg-pinentry-mode 'loopback)

;; Set default alert style to send desktop notifications.
;; libnotify is Linux-only; fall back to a plain message on Windows.
(setq alert-default-style
      (if (eq system-type 'windows-nt) 'message 'libnotify))

;; Copy to system clipboard in terminal
(use-package clipetty
  :diminish
  :if (not (display-graphic-p))
  :hook (after-init . global-clipetty-mode))

;; Copy links to system clipboard in terminal Emacs
(define-advice browse-url
    (:around (orig-fun &rest args) copy-url-if-termainl)
  (if (display-graphic-p)
      (apply orig-fun args)
    (let ((url (nth 0 args)))
      (message "Clipetty link: %s" url)
      (clipetty--emit (clipetty--osc url t)))))

;; Tramp's /sudo:: method assumes a Unix sudo and /bin/sh; on Windows
;; ownership checks misfire on the user profile dir and sudo.exe rejects
;; the arguments, so only enable this elsewhere.
(unless (eq system-type 'windows-nt)
  (use-package auto-sudoedit
    :diminish
    :config
    (auto-sudoedit-mode)))

;; Add Info files to Emacs
(unless (eq system-type 'windows-nt)
  (with-eval-after-load 'info
    (dolist (path '("/usr/local/share/info"
		    "/usr/share/info"))
      (add-to-list 'Info-directory-list path))))

;; Ensure Emacs is started in the user's home directory
(add-hook 'emacs-startup-hook
	  (lambda ()
	    (with-current-buffer (get-scratch-buffer-create)
	      (setq default-directory (expand-file-name "~/")))))

;;; General Behavior
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Map yes and no to y and n
(if (boundp 'use-short-answers)
    (setq use-short-answers t)
  (defalias 'yes-or-no-p 'y-or-n-p))

;; Disable visual and audible bell
(setq ring-bell-function 'ignore)

;; Suppress auto revert messages
(setq auto-revert-verbose nil)

;; Automatically kill all active processes when closing Emacs
(setq confirm-kill-processes nil)

;; Use minibuffer whilst in the minibuffer
(setopt enable-recursive-minibuffers t)

;; Ensure new frames are focused
(defun my/focus-new-client-frame ()
  (select-frame-set-input-focus (selected-frame)))
(add-hook 'server-after-make-frame-hook #'my/focus-new-client-frame)

;; Show number of matches in the minibuffer
(setq isearch-lazy-count t)

;; Faster mark popping
(setq set-mark-command-repeat-pop t)

;; Delete selection on insert
(delete-selection-mode)

;; Save clipboard before killing
(setq save-interprogram-paste-before-kill t)

;; No duplicates in the kill ring
(setq kill-do-not-save-duplicates t)

;; Hide inapplicable commands for current major mode
(setq read-extended-command-predicate #'command-completion-default-include-p)

(setq mouse-wheel-scroll-amount '(1 ((shift) . 1)) ; Scroll line by line
      mouse-wheel-progressive-speed t              ; Keep scroll speed constant
      scroll-conservatively 10                     ; Scroll smoothly near borders
      scroll-margin 5)                             ; Keep lines visible at edges

(when (eq system-type 'windows-nt)
  (let ((gnu-bin "C:/Program Files/Git/usr/bin"))
    (add-to-list 'exec-path gnu-bin)
    (setenv "PATH" (concat gnu-bin ";" (getenv "PATH")))))

(use-package rg)

;;; Text
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Clean up unnecessary whitespace on save
(add-hook 'before-save-hook 'whitespace-cleanup)

(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8)

;; Automatic line breaking
(add-hook 'text-mode-hook 'turn-on-auto-fill)

;; Spell checking
(use-package ispell
  :ensure nil
  :init
  ;; Use the patched dictionaries kept next to init.el in dotfiles
  ;; (hunspell/README.md explains the patch: ' added to WORDCHARS so
  ;; "doesn't" is one word). `file-truename' follows the init.el
  ;; symlink back into the dotfiles repo. DICPATH tells hunspell where
  ;; to find them; the alist tells Emacs where the .aff files are, so it
  ;; derives the same word characters. Same setup on every machine;
  ;; only the hunspell program itself needs to be installed.
  (let ((dir (expand-file-name
	      "hunspell" (file-name-directory (file-truename user-init-file)))))
    (when (file-directory-p dir)
      (setenv "DICPATH" dir)
      (setq ispell-hunspell-dict-paths-alist
	    (mapcar (lambda (lang)
		      (list lang (expand-file-name (concat lang ".aff") dir)))
		    '("sv_SE" "en_US")))))
  :custom
  (ispell-program-name "hunspell")
  (ispell-dictionary "sv_SE,en_US")
  :config
  (my/safely "ispell"
    (ispell-set-spellchecker-params)
    (ispell-hunspell-add-multi-dic "sv_SE,en_US")))

(use-package flyspell
  :ensure nil
  :hook ((text-mode . flyspell-mode)
	 (prog-mode . flyspell-prog-mode))
  :bind* ("C-c s" . flyspell-check-previous-highlighted-word))

(defun my/spell-check-buffer ()
  "Run the appropriate interactive spell check for the current buffer."
  (interactive)
  (if (derived-mode-p 'prog-mode)
      (ispell-comments-and-strings)
      (ispell-buffer)))

(keymap-global-set "C-c S" #'my/spell-check-buffer)

(setq rectangle-preview t)

(keymap-global-set "C-c j" 'delete-indentation)

;;; Keybindings
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Easier repeating of commands
(repeat-mode 1)

;; Additional keybinding for M-x
(keymap-global-set "C-c k" 'execute-extended-command)

;; Increase/decrease text scale
(keymap-global-set "C-=" #'text-scale-increase)
(keymap-global-set "C-+" #'text-scale-increase)
(keymap-global-set "C--" #'text-scale-decrease)

;; Make escape quit prompts
(keymap-global-set "<escape>" 'keyboard-escape-quit)

;; Keybind workarounds for terminal Emacs
(define-key key-translation-map (kbd "C-x ,") (kbd "C-x C-;"))
(define-key key-translation-map (kbd "C-c ,") (kbd "C-c C-,"))

(defun my/insert-line-below ()
  "Insert an empty line below the current line."
  (interactive)
  (save-excursion
    (end-of-line)
    (open-line 1)))

(defun my/insert-line-above ()
  "Insert an empty line above the current line."
  (interactive)
  (save-excursion
    (end-of-line 0)
    (open-line 1)))

(keymap-global-set "S-<return>" #'my/insert-line-below)
(keymap-global-set "C-<return>" #'my/insert-line-above)

(keymap-global-set "M-g r" 'recentf)

(keymap-global-set "M-s g" 'grep)
(keymap-global-set "M-s r" 'rg)
(keymap-global-set "M-s f" 'find-name-dired)

;; Use vim-like word navigation
(my/safely "viper word navigation"
  (require 'viper-cmd)
  (global-set-key (kbd "M-F") 'viper-forward-word)
  (global-set-key (kbd "M-B") 'backward-to-word))

(keymap-global-set "M-o" 'other-window)

;; Window resizing
(keymap-global-set "C-<down>" 'enlarge-window)
(keymap-global-set "C-<up>" 'shrink-window)
(keymap-global-set "C-<left>" 'shrink-window-horizontally)
(keymap-global-set "C-<right>" 'enlarge-window-horizontally)

(keymap-global-set "C-x w s" 'window-swap-states)

;; Keyboard-invoked menus
(use-package casual
  :init
  (casual-init))

(add-hook 'outline-minor-mode-hook
	  (lambda ()
	    (keymap-set outline-minor-mode-map "C-c C-n" #'outline-next-visible-heading)
	    (keymap-set outline-minor-mode-map "C-c C-p" #'outline-previous-visible-heading)))

;;; Programming
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(use-package prog-mode
  :ensure nil
  :hook (prog-mode . (lambda ()
		       (subword-mode)
		       (show-paren-mode)
		       (electric-pair-mode))))

;; Git interface
(use-package magit
  :defer t
  :custom
  (magit-display-buffer-function
   #'magit-display-buffer-same-window-except-diff-v1)
  :bind
  ("C-c g" . magit-status)
  :config
  (setq w32-pipe-read-delay 0
	w32-pipe-buffer-size (* 64 1024)))

;; Show Git diff in margin
(use-package diff-hl
  :init
  (diff-hl-margin-mode)
  (global-diff-hl-mode)
  (add-hook 'magit-post-refresh-hook 'diff-hl-magit-post-refresh))

;; Common file types
(use-package csv-mode)
(use-package ini-mode)
(use-package rasi-mode)
(use-package kdl-mode)

;; Markdown
;; Prefer the built-in tree-sitter mode; if it's missing or its setup
;; fails, fall back to markdown-mode from MELPA.
(unless (and (locate-library "markdown-ts-mode")
	     (my/safely "markdown-ts-mode"
	       (require 'markdown-ts-mode)
	       (with-eval-after-load 'markdown-ts-mode
		 (require 'markdown-ts-mode-x))
	       (dolist (pat '("\\.md\\'" "\\.mdx\\'" "\\.markdown\\'"))
		 (add-to-list 'auto-mode-alist (cons pat 'markdown-ts-mode)))
	       t))
  (use-package markdown-mode))

;; Generate a table of contents for markdown files
(use-package markdown-toc)

;; Treesitter
(when (version<= "31.1" emacs-version)
  (setopt treesit-auto-install-grammar 'always
	  treesit-enabled-modes t)

  (dolist (recipe '((yaml       "https://github.com/ikatyang/tree-sitter-yaml")
		    (tsx        "https://github.com/tree-sitter/tree-sitter-typescript"
				"master" "tsx/src")))
    (add-to-list 'treesit-language-source-alist recipe))

  (dolist (mapping '(("\\.sh\\'"      . bash-ts-mode)
		     ("\\.c\\'"       . c-ts-mode)
		     ("\\.h\\'"       . c-ts-mode)
		     ("\\.cpp\\'"     . c++-ts-mode)
		     ("\\.cc\\'"      . c++-ts-mode)
		     ("\\.hpp\\'"     . c++-ts-mode)
		     ("\\.css\\'"     . css-ts-mode)
		     ("\\.html?\\'"   . html-ts-mode)
		     ("\\.java\\'"    . java-ts-mode)
		     ("\\.[cm]?js\\'" . js-ts-mode)
		     ("\\.json\\'"    . json-ts-mode)
		     ("\\.py[iw]?\\'" . python-ts-mode)
		     ("\\.ya?ml\\'"   . yaml-ts-mode)
		     ("\\.tsx\\'"     . tsx-ts-mode)))
    (add-to-list 'auto-mode-alist mapping))

  ;; Guard each language separately so that one failed grammar
  ;; (offline, no C compiler, bad recipe) doesn't skip the rest
  (dolist (lang '(bash c cpp css html java javascript json
		       python yaml tsx))
    (unless (treesit-language-available-p lang)
      (my/safely (format "treesit grammar: %s" lang)
	(treesit-install-language-grammar lang)))))

(unless (eq system-type 'windows-nt)
  (use-package eglot
    :ensure t
    :hook ((python-ts-mode . eglot-ensure)
	   (java-ts-mode . eglot-ensure)
	   (bash-ts-mode . eglot-ensure)
	   (sh-mode . eglot-ensure))
    :config
    (add-to-list 'eglot-server-programs
		 '((sh-mode bash-ts-mode) . ("bash-language-server" "start")))

    (add-to-list 'eglot-server-programs
		 '(python-ts-mode . ("pylsp")))))

;;; Completions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(use-package vertico
  :init
  (vertico-mode 1)
  :config
  (setq vertico-scroll-margin 0
	vertico-count 5
	vertico-resize t
	vertico-cycle t))

;; Better completion style.
;; :demand + moving the vars into :config (rather than :custom) means
;; completion-styles only ever gets set to include `orderless' once
;; the package has actually loaded and registered itself in
;; completion-styles-alist; otherwise every minibuffer completion
;; command in Emacs would error with "Invalid completion style".
(use-package orderless
  :demand t
  :config
  (setq completion-styles '(orderless basic)
	completion-category-overrides
	'((file (styles partial-completion)))
	completion-category-defaults nil
	completion-pcm-leading-wildcard t))

;; Completions
(use-package corfu
  :init
  (global-corfu-mode)
  :config
  ;; Use <TAB> for both indentation & completion
  (setq tab-always-indent 'complete
	completion-cycle-threshold 1))

;; Completion extensions
(use-package cape
  :init
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  (add-hook 'completion-at-point-functions #'cape-abbrev)
  (add-hook 'completion-at-point-functions #'cape-file)
  (add-hook 'completion-at-point-functions #'cape-elisp-block))

;; Annotations for the minibuffer
(use-package marginalia
  :init
  (marginalia-mode 1))

;; More detailed help buffers
(use-package helpful
  :defer t
  :bind (:map helpful-mode-map
	      ("q" . (lambda ()
		       (interactive)
		       (quit-window))))
  :init
  ;; Note that the built-in `describe-function' includes both functions
  ;; and macros. `helpful-function' is functions only, so we provide
  ;; `helpful-callable' as a drop-in replacement.
  (global-set-key (kbd "C-h f") #'helpful-callable)
  (global-set-key (kbd "C-h v") #'helpful-variable)
  (global-set-key (kbd "C-h k") #'helpful-key)
  (global-set-key (kbd "C-h x") #'helpful-command))

(use-package embark
  :config
  ;; Use Embark to help with command discovery
  (setq prefix-help-command #'embark-prefix-help-command))

(use-package nerd-icons-corfu
  :after corfu
  :init
  (add-to-list 'corfu-margin-formatters
	       #'nerd-icons-corfu-formatter))

;;; Windows
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Undo and redo changes in window layout
(winner-mode 1)

;; Make switching buffers more consistent
(setopt switch-to-buffer-obey-display-actions t
	switch-to-buffer-in-dedicated-window 'pop)

;; Automatically switch focus to new window when it is created
(defun my/split-and-follow-horizontally ()
  (interactive)
  (split-window-below)
  (balance-windows)
  (other-window 1))

(global-set-key (kbd "C-x 2") 'my/split-and-follow-horizontally)

(defun my/split-and-follow-vertically ()
  (interactive)
  (split-window-right)
  (balance-windows)
  (other-window 1))

(global-set-key (kbd "C-x 3") 'my/split-and-follow-vertically)

;; Don't open a new window for ediff
(setq ediff-window-setup-function #'ediff-setup-windows-plain)

;; Reuse man page windows
(setq Man-notify-method 'thrifty)

(define-advice Man-notify-when-ready (:after (man-buffer) select-window)
  "Select the window MAN-BUFFER ends up in, regardless of Man-notify-method's
own selection behavior (`thrifty' deliberately doesn't select)."
  (when (eq Man-notify-method 'thrifty)
    (let ((win (get-buffer-window man-buffer t)))
      (when win
	(select-window win)))))

;; Auto focus help-mode windows
(setq help-window-select t)

;; Proportionally resize windows
(setq window-combination-resize t)

;; Reversible <C-x 1>
(defun toggle-delete-other-windows ()
  "Delete other windows in frame if any, or restore previous window config."
  (interactive)
  (if (and winner-mode
	   (equal (selected-window) (next-window)))
      (winner-undo)
    (delete-other-windows)))

(global-set-key (kbd "C-x 1")
		#'toggle-delete-other-windows)

(defun my/select-window (window &rest _)
  "Select WINDOW for display-buffer-alist"
  (select-window window))

;; Settings for displaying buffers
(setq display-buffer-alist
      '(((or . ((derived-mode . helpful-mode)
		(derived-mode . Man-mode)
		(derived-mode . occur-mode)))
	 (display-buffer-reuse-mode-window
	  display-buffer-at-bottom)
	 (mode . (helpful-mode Man-mode occur-mode))
	 (body-function . my/select-window)
	 (reusable-frames . visible)
	 (preserve-size . (t . t)))

	((or . ((derived-mode . compilation-mode)))
	 (display-buffer-reuse-window
	  display-buffer-same-window)
	 (body-function . my/select-window)
	 (dedicated . t)
	 (inhibit-same-window . nil)
	 (preserve-size . (t . t)))

	;; Hide compilation windows
	("\\*compilation\\*" display-buffer-no-window
	 (allow-no-window . t))))

;;; UI
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Set default frame dimensions
(add-to-list 'default-frame-alist '(height . 30))
(add-to-list 'default-frame-alist '(width . 90))

;; Show column number in status bar
(column-number-mode)

;; Show fringes
(fringe-mode 8)

;; Hide tab bar if only one tab
(setq tab-bar-show 1)

;; Make line numbers relative
(setq display-line-numbers-type 'relative
      display-line-numbers-width-start t)

;; Display line numbers in the below modes
(dolist (hook '(conf-mode-hook
		prog-mode-hook
		text-mode-hook
		markdown-mode-hook
		org-mode-hook))
  (add-hook hook 'display-line-numbers-mode))

;; Set font
;; "monospace"/"sans" are fontconfig aliases that only resolve on
;; Linux; Windows needs real installed font family names instead.
;; Under the daemon, init runs with no GUI frame, so `find-font' fails;
;; defer until a graphical frame exists.
(defun my/setup-fonts (&optional frame)
  "Set default, fixed-pitch and variable-pitch fonts for FRAME."
  (let ((frame (or frame (selected-frame))))
    (when (display-graphic-p frame)
      (with-selected-frame frame
	(my/safely "fonts"
	  (let ((mono-spaced-font
		 (cond
		  ((eq system-type 'windows-nt)
		   (cond
		    ((find-font (font-spec :name "Noto Sans Mono")) "Noto Sans Mono")
		    ((find-font (font-spec :name "Cascadia Code")) "Cascadia Code")
		    (t "Courier New")))
		  (t "monospace")))
		(proportionately-spaced-font
		 (cond
		  ((eq system-type 'windows-nt)
		   (cond
		    ((find-font (font-spec :name "Noto Sans")) "Noto Sans")
		    ((find-font (font-spec :name "Segoe UI")) "Segoe UI")
		    (t "Arial")))
		  (t "sans"))))
	    (set-face-attribute 'default nil
				:family mono-spaced-font :height 115)
	    (set-face-attribute 'fixed-pitch nil
				:family mono-spaced-font :height 1.15)
	    (set-face-attribute 'variable-pitch nil
				:family proportionately-spaced-font :height 1.1)))))))

(if (daemonp)
    (add-hook 'after-make-frame-functions #'my/setup-fonts)
  (my/setup-fonts))

(defun my/disable-all-themes ()
  "Disable all active themes."
  (dolist (theme custom-enabled-themes)
    (disable-theme theme)))

(defun my/enable-theme (theme)
  "Interactively enable the specified THEME and disable all other themes."
  (interactive
   (list
    (completing-read
     "Choose theme: "
     (mapcar #'symbol-name
	     (custom-available-themes)))))
  (my/disable-all-themes)
  (load-theme (intern theme) t)
  (customize-save-variable 'my-chosen-theme theme))

;; Remember last used theme between sessions,
;; default to modus-operandi-tinted.
;; If the saved theme can't be loaded (e.g. its package was removed),
;; fall back to the default instead of aborting startup.
(defun my/restore-or-default-theme ()
  (unless (boundp 'my-chosen-theme)
    (setq my-chosen-theme "standard-dark"))
  (unless (my/safely "saved theme"
	    (my/enable-theme my-chosen-theme)
	    t)
    (my/safely "fallback theme"
      (my/enable-theme "standard-dark"))))

(add-hook 'after-init-hook #'my/restore-or-default-theme)

;; Hide minor modes in modeline
(use-package diminish
  :diminish (auto-fill-function
	     centered-window-mode
	     eldoc-mode
	     evil-collection-unimpaired-mode
	     org-indent-mode
	     abbrev-mode
	     flymake-mode
	     hs-minor-mode))

(with-eval-after-load 'subword
  (my/safely "diminish subword"
    (diminish 'subword-mode)))

;; Show full path to file in header line
(defun my/set-header-line-for-files-only ()
  "Set `header-line-format` to show file name info only in file-visiting buffers."
  (setq header-line-format
	(when buffer-file-name
	  (let ((file-name
		 (abbreviate-file-name buffer-file-name)))
	    (concat
	     (propertize file-name
			 'face 'italic))))))

(add-hook 'after-change-major-mode-hook
	  #'my/set-header-line-for-files-only)

;; Visualize color codes in text
(use-package colorful-mode
  :diminish
  :defer nil
  :config
  (global-colorful-mode t))

;; Enable context menu (mouse-click menu)
(dolist (hook '(text-mode-hook
		prog-mode-hook
		dired-mode-hook))
  (add-hook hook 'context-menu-mode))

;; Consider all themes as safe
(setq custom-safe-themes t)

;; Don't render cursors in non-focused windows
(setq-default cursor-in-non-selected-windows nil)
(setq highlight-nonselected-windows nil)

(use-package standard-themes)

;; Enable hl-line-mode in file buffers,
;; but exclude certain unwanted modes
(defun my/maybe-enable-hl-line ()
  (when (and buffer-file-name
	     (not (derived-mode-p 'image-mode 'pdf-view-mode 'doc-view-mode)))
    (hl-line-mode 1)))

(add-hook 'find-file-hook #'my/maybe-enable-hl-line)
(add-hook 'after-save-hook #'my/maybe-enable-hl-line)

(use-package yascroll
  :config
  (global-yascroll-bar-mode 1)
  (setq yascroll:delay-to-hide 1.5))

;;; Org Mode
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(use-package org
  :ensure nil
  :bind (("C-c a"     . org-agenda)
	 ("C-c c"     . org-capture)
	 ("C-c l"     . org-store-link)
	 ("C-c M-RET" . org-insert-todo-heading))
  :config
  ;; org-directory defaults to the personal notes dir, but local.el
  ;; (loaded early in this file, well before org is ever required)
  ;; can set `my/work-org-directory' to point somewhere else on a
  ;; given machine, e.g. a work-only notes folder.
  (setq org-directory (or (bound-and-true-p my/work-org-directory)
			  "~/notes/org")
	org-archive-location (concat org-directory "/arkiv.org::")
	;; local.el can set `my/org-todo-keywords' to override these.
	org-todo-keywords (or (bound-and-true-p my/org-todo-keywords)
			      '((sequence "TODO" "|" "DONE")))
	org-M-RET-may-split-line '((default . nil))
	org-insert-heading-respect-content t
	org-log-done 'time
	org-log-into-drawer t
	org-enforce-todo-dependencies t)

  ;; No `noerror' on this one, so a missing file would otherwise
  ;; abort the rest of the org config
  (my/safely "sv-kalender"
    (load "sv-kalender"))

  ;; Refile settings
  ;; local.el can set `my/org-refile-targets' to override the defaults.
  (setq org-default-notes-file
	(concat org-directory "/inkorg.org")
	org-refile-targets
	(or (bound-and-true-p my/org-refile-targets)
	    '(("todo.org"           :maxlevel . 2)
	      ("rep.org"            :maxlevel . 1)
	      ("arkiv.org"          :level    . 0)
	      ("media_arkiv.org"    :maxlevel . 1)
	      ("varia.org"          :maxlevel . 1)
	      ("kalender.org"       :level    . 0)))
	org-refile-use-outline-path 'file
	org-outline-path-complete-in-steps nil)

  ;; Appearance
  (setq org-tags-column 0
	org-src-preserve-indentation t
	;; Hide file names in agenda buffer
	org-agenda-prefix-format
	'((agenda . " %i %?-12t% s")
	  (todo   . " %i %-12:c")
	  (tags   . " %i %-12:c")
	  (search . " %i %-12:c"))
	org-ellipsis " ▾"
	org-startup-folded "content"))

;; Generate a table of contents
(use-package toc-org
  :hook (org-mode . toc-org-mode))

(use-package org-agenda
  :ensure nil
  :after org
  :config
  (setq org-agenda-span 'day
	org-agenda-tags-column 0
	org-agenda-start-on-weekday nil
	org-agenda-skip-scheduled-if-deadline-is-shown t
	org-agenda-skip-deadline-if-done t
	org-agenda-skip-scheduled-if-done t
	org-agenda-todo-list-sublevels t

	;; Time grid settings
	org-agenda-time-grid
	'((daily today require-timed remove-match)
	  (800 1000 1200 1400 1600 1800 2000)
	  "...."
	  "------------")
	org-agenda-current-time-string "← now")

  ;; Agenda files: every .org file in org-directory, plus (recursively)
  ;; every .org file in `my/org-agenda-extra-directories', which
  ;; local.el can set. arkiv.org and anything under a directory named
  ;; "archive" are left out. Recomputed each time the agenda opens, so
  ;; new files show up without restarting Emacs.
  (defun my/org-agenda-files-list ()
    (let ((files
	   (append
	    ;; directory-files errors if the directory doesn't exist
	    ;; (e.g. on a fresh machine)
	    (when (file-directory-p org-directory)
	      (directory-files org-directory t "\\.org\\'"))
	    (mapcan (lambda (dir)
		      (when (file-directory-p dir)
			(directory-files-recursively dir "\\.org\\'")))
		    (bound-and-true-p my/org-agenda-extra-directories)))))
      (delete-dups
       (seq-remove
	(lambda (f)
	  (or (string= (file-name-nondirectory f) "arkiv.org")
	      (member "archive" (split-string (file-name-directory f) "/" t))))
	;; file-truename normalizes e.g. "C:/" vs "c:/" so the same
	;; file found two ways isn't listed twice.
	(mapcar #'file-truename files)))))

  (defun my/org-agenda-refresh-files (&rest _)
    (setq org-agenda-files (my/org-agenda-files-list)))

  (my/org-agenda-refresh-files)
  (advice-add 'org-agenda :before #'my/org-agenda-refresh-files)

  ;; local.el can add machine-specific views via
  ;; `my/org-agenda-extra-commands'.
  (setq org-agenda-custom-commands
	(append
	 '(("w" "Week agenda"
	    ((agenda ""
		     ((org-agenda-span 'week)))))
	   ("k" "Month agenda"
	    ((agenda ""
		     ((org-agenda-span 'month))))))
	 (bound-and-true-p my/org-agenda-extra-commands)))

  ;; Date heading settings
  (custom-set-faces
   '(org-agenda-date
     ((t (:height 1.0
		  :weight bold
		  :background unspecified))))
   '(org-agenda-date-today
     ((t (:height 1.3
		  :weight bold
		  :background unspecified
		  :underline unspecified)))))

  (add-hook 'org-agenda-finalize-hook (lambda () (goto-char (point-min))) 90))

(use-package org-capture
  :ensure nil
  :after org
  :config
  ;; Don't save org capture bookmarks
  (setq org-bookmark-names-plist nil
	org-capture-bookmark nil)
  :custom
  ;; my/org-capture-inbox-file lets local.el redirect where Task/Note
  ;; captures land on a given machine (e.g. straight to todo.org
  ;; instead of the personal inkorg.org inbox).
  ;; my/org-capture-extra-templates lets local.el add machine-specific
  ;; templates after the shared ones.
  (org-capture-templates
   (let ((inbox (or (bound-and-true-p my/org-capture-inbox-file) "inkorg.org")))
     (append
      `(("t" "Task" entry (file ,inbox)
	 "* TODO %?\n%i\n")

	("l" "Task with link" entry (file ,inbox)
	 "* TODO %?\n%i\n%a")

	("n" "Note" entry (file ,inbox)
	 "* %?\n%i\n")

	("e" "Calendar event" entry (file "kalender.org")
	 "* %?\n%^t"))
      (bound-and-true-p my/org-capture-extra-templates)))))

(unless (bound-and-true-p my/disable-org-contacts)
  (use-package org-contacts
    :after org
    :pin melpa
    :custom
    (org-contacts-files (list (expand-file-name "kontakter.org" org-directory)))))

(use-package org-wild-notifier
  :defer 15
  :config
  (org-wild-notifier-mode)
  (setq org-wild-notifier-day-wide-alert-times
	'("07:00")))

(defun my/org-review-inboxes ()
  (interactive)
  (find-file (expand-file-name "inkorg.org" org-directory))
  (delete-other-windows)
  (split-window-right)
  (find-file-other-window (expand-file-name "mob_inkorg.org" org-directory))
  (other-window 1)
  (beginning-of-buffer)
  (org-next-visible-heading 1))

(use-package org-web-tools)

;;; Misc
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; vterm needs a compiled native module (cmake/libtool/a C toolchain)
;; that's a pain to set up on Windows, so it's skipped there entirely.
;; Wrapping in `unless' rather than relying on :if/:ensure keyword
;; semantics, since :ensure doesn't accept an arbitrary expression and
;; :if alone doesn't reliably prevent package-install from running.
(unless (eq system-type 'windows-nt)
  (use-package vterm
    :custom
    (term-prompt-regexp "^[^#$%>\n]*[#$%>] *")
    (vterm-shell "zsh")
    (vterm-max-scrollback 10000))

  ;; Open multiple vterm buffers
  (use-package multi-vterm
    :bind
    ("C-c T" . multi-vterm-dedicated-toggle)
    ("C-c t" . multi-vterm)
    :config
    (setq multi-vterm-dedicated-window-height-percent 30)))

;; Fall back to eshell on the same keybinding where vterm is
;; unavailable
(when (eq system-type 'windows-nt)
  (keymap-global-set "C-c t" #'eshell))

(use-package dired
  :ensure nil
  :hook ((dired-mode . dired-hide-details-mode)
	 (dired-mode . my/dired-restore-text-scale))
  :bind
  (:map dired-mode-map
	("b" . dired-up-directory))
  :custom
  (dired-listing-switches
   "-lAhv --group-directories-first")
  (dired-kill-when-opening-new-dired-buffer t)
  :config
  (defvar my/dired-text-scale 0
    "Text scale amount shared across Dired buffers.")

  (defun my/dired-save-text-scale ()
    "Remember the current text scale when changed in a Dired buffer."
    (when (derived-mode-p 'dired-mode)
      (setq my/dired-text-scale text-scale-mode-amount)))

  (defun my/dired-restore-text-scale ()
    "Apply the remembered text scale to a new Dired buffer."
    (text-scale-set my/dired-text-scale))

  (add-hook 'text-scale-mode-hook #'my/dired-save-text-scale))

(use-package dired-open)

(use-package auctex
  :config
  (setq TeX-auto-save t
	TeX-parse-self t
	TeX-view-program-selection
	'((output-pdf "PDF Tools"))
	TeX-view-program-list
	'(("PDF Tools"
	   TeX-pdf-tools-sync-view))
	TeX-source-correlate-start-server t
	TeX-source-correlate-mode 1)
  (add-hook 'TeX-after-compilation-finished-functions
	    #'TeX-revert-document-buffer))

(use-package pdf-tools
  :config
  (add-to-list 'auto-mode-alist '("\\.pdf\\'" . pdf-view-mode)))

;; Local Variables:
;; outline-minor-mode-cycle: t
;; outline-regexp: ";;; "
;; eval: (outline-minor-mode)
;; eval: (outline-hide-body)
;; End:
