;;;; Run commands in a popup frame  -*- lexical-binding: t; -*-

(defun prot-window-delete-popup-frame (&rest _)
  "Kill selected frame if it has parameter `prot-window-popup-frame'.
Use this function via a hook or as advice."
  (when (frame-parameter nil 'prot-window-popup-frame)
    (delete-frame)))

(defun prot-window--graphical-display ()
  "Return the name of the graphical display to open a frame on, or nil."
  (cond
   ((eq system-type 'windows-nt) "w32")
   ((featurep 'pgtk) (or (getenv "WAYLAND_DISPLAY") (getenv "DISPLAY")))
   (t (getenv "DISPLAY"))))

(defun prot-window--make-popup-frame (parameters)
  "Return a new graphical frame with PARAMETERS.
Work even when called from a daemon that has no graphical frame yet,
where `make-frame' would otherwise inherit the daemon's placeholder
terminal and fail."
  (if (seq-some #'display-graphic-p (frame-list))
      (make-frame parameters)
    (if-let* ((display (prot-window--graphical-display)))
	(make-frame-on-display display parameters)
      (user-error "No graphical display found in the daemon's environment"))))

(defmacro prot-window-define-with-popup-frame (command &optional title)
  "Define interactive function which calls COMMAND in a new frame.
Make the new frame have the `prot-window-popup-frame' parameter.
TITLE, if non-nil, is the frame name; it defaults to the command name."
  `(defun ,(intern (format "prot-window-popup-%s" command)) ()
     ,(format "Run `%s' in a popup frame with `prot-window-popup-frame' parameter.
Also see `prot-window-delete-popup-frame'." command)
     (interactive)
     (let ((frame (prot-window--make-popup-frame
		   '((prot-window-popup-frame . t)
		     (name . ,(or title (format "%s" command)))))))
       (select-frame frame)
       (switch-to-buffer " prot-window-hidden-buffer-for-popup-frame")
       (condition-case nil
	   (let ((org-agenda-window-setup 'current-window))
	     (call-interactively ',command))
	 ((quit error user-error)
	  (delete-frame frame))))))

(declare-function org-capture "org-capture" (&optional goto keys))
(declare-function org-agenda "org" (&optional arg keys restriction))
(defvar org-capture-after-finalize-hook)
(defvar org-agenda-window-setup)

;;;###autoload (autoload 'prot-window-popup-org-capture "prot-window-popup" nil t)
(prot-window-define-with-popup-frame org-capture "Org Global Capture")

;;;###autoload (autoload 'prot-window-popup-org-agenda "prot-window-popup" nil t)
(prot-window-define-with-popup-frame org-agenda "Org Global Agenda")

(add-hook 'org-capture-after-finalize-hook #'prot-window-delete-popup-frame)

;; Close the popup frame when the agenda is dismissed.
(with-eval-after-load 'org-agenda
  (advice-add 'org-agenda-quit :after #'prot-window-delete-popup-frame)
  (advice-add 'org-agenda-exit :after #'prot-window-delete-popup-frame))

(provide 'prot-window-popup)
;;; prot-window-popup.el ends here
