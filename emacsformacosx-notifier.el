;;; emacsformacosx-notifier.el --- Notify about new emacsformacosx.com releases  -*- lexical-binding: t; -*-

;; Copyright (C) 2026 NAGASHIMA Masahiko

;; Author: NAGASHIMA Masahiko
;; URL: https://github.com/nagashima/emacsformacosx-notifier
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: convenience
;; SPDX-License-Identifier: MIT

;;; Commentary:

;; Binaries from https://emacsformacosx.com/ neither update themselves nor
;; tell you when a new version is out.  This package tells you.  It only
;; notifies; it never downloads or installs anything.
;;
;; Enable automatic checks (weekly by default):
;;
;;   (emacsformacosx-notifier-mode 1)
;;
;; Check right now:
;;
;;   M-x emacsformacosx-notifier-check
;;
;; This is an unofficial tool, not affiliated with emacsformacosx.com.

;;; Code:

(require 'button)
(require 'url)

(defgroup emacsformacosx-notifier nil
  "Notify about new Emacs releases on emacsformacosx.com."
  :group 'convenience
  :prefix "emacsformacosx-notifier-")

(defcustom emacsformacosx-notifier-interval-days 7
  "Number of days between automatic checks."
  :type 'number)

(defcustom emacsformacosx-notifier-state-file
  (locate-user-emacs-file "emacsformacosx-notifier.eld")
  "File recording the time of the last check and the ignored version."
  :type 'file)

(defconst emacsformacosx-notifier--feed-url
  "https://emacsformacosx.com/atom/release"
  "Feed listing the official releases.")

(defconst emacsformacosx-notifier--download-url
  "https://emacsformacosx.com/"
  "Page opened by the download button.
This is fixed on purpose: URLs found in the feed are never opened.")

(defconst emacsformacosx-notifier--buffer-name "*emacsformacosx-notifier*"
  "Name of the notification buffer.")

(defconst emacsformacosx-notifier--timeout 30
  "Seconds to wait for the feed before giving up.")

(defvar emacsformacosx-notifier--timer nil
  "Timer that periodically looks whether a check is due.")

;;;; State file

(defun emacsformacosx-notifier--read-state ()
  "Return the recorded state as a plist, or nil if missing or broken."
  (let ((state (ignore-errors
                 (with-temp-buffer
                   (insert-file-contents emacsformacosx-notifier-state-file)
                   (read (current-buffer))))))
    (and (proper-list-p state)
         (zerop (mod (length state) 2))
         state)))

(defun emacsformacosx-notifier--record (key value)
  "Set KEY to VALUE in the state file."
  (let ((state (plist-put (emacsformacosx-notifier--read-state) key value))
        (print-length nil)
        (print-level nil))
    (make-directory (file-name-directory
                     (expand-file-name emacsformacosx-notifier-state-file))
                    t)
    (with-temp-file emacsformacosx-notifier-state-file
      (prin1 state (current-buffer))
      (insert "\n"))))

(defun emacsformacosx-notifier--elapsed-p (time days now)
  "Return non-nil if at least DAYS have passed from TIME to NOW.
TIME and NOW are in seconds.  A missing or future TIME counts as elapsed."
  (or (not (numberp time))
      (> time now)
      (>= (- now time) (* days 86400))))

(defun emacsformacosx-notifier--due-p (state now)
  "Return non-nil if STATE says an automatic check is due at NOW.
After a failure, the next attempt is made one day later."
  (let ((days emacsformacosx-notifier-interval-days))
    (and (emacsformacosx-notifier--elapsed-p
          (plist-get state :last-success) days now)
         (emacsformacosx-notifier--elapsed-p
          (plist-get state :last-attempt) (min days 1) now))))

;;;; Feed

(defun emacsformacosx-notifier--latest-in-buffer ()
  "Return the newest Emacs version in the current feed buffer, or nil."
  (goto-char (point-min))
  (let ((latest nil))
    (while (re-search-forward
            "Emacs-\\([0-9]+\\(?:\\.[0-9]+\\)+\\)\\(?:-[0-9]+\\)?-universal\\.dmg"
            nil t)
      (let ((version (match-string 1)))
        (when (or (null latest) (version< latest version))
          (setq latest version))))
    latest))

(defun emacsformacosx-notifier--fetch (callback)
  "Fetch the feed asynchronously and call CALLBACK once with the result.
The result is the newest version as a string, or nil on failure."
  (let* ((done nil)
         (timer nil)
         (buffer nil)
         (finish (lambda (latest)
                   (unless done
                     (setq done t)
                     (when timer (cancel-timer timer))
                     (funcall callback latest)))))
    (condition-case nil
        (progn
          (setq buffer
                (url-retrieve
                 emacsformacosx-notifier--feed-url
                 (lambda (status)
                   (let ((latest (unless (plist-get status :error)
                                   (emacsformacosx-notifier--latest-in-buffer))))
                     (kill-buffer (current-buffer))
                     (funcall finish latest)))
                 nil t t))
          (unless done
            (setq timer
                  (run-at-time
                   emacsformacosx-notifier--timeout nil
                   (lambda ()
                     (funcall finish nil)
                     (when (buffer-live-p buffer)
                       (let ((process (get-buffer-process buffer))
                             (kill-buffer-query-functions nil))
                         (when process (delete-process process))
                         (when (buffer-live-p buffer)
                           (kill-buffer buffer)))))))))
      (error (funcall finish nil)))))

;;;; Notification

(defvar emacsformacosx-notifier-notice-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map (make-composed-keymap button-buffer-map
                                                 special-mode-map))
    map)
  "Keymap for `emacsformacosx-notifier-notice-mode'.")

(define-derived-mode emacsformacosx-notifier-notice-mode special-mode
  "Emacs-Update"
  "Major mode for the notification buffer."
  :interactive nil
  (setq-local cursor-in-non-selected-windows nil)
  (setq-local revert-buffer-function #'ignore))

(defun emacsformacosx-notifier--close ()
  "Close the notification."
  (let ((buffer (get-buffer emacsformacosx-notifier--buffer-name)))
    (when buffer
      (let ((window (get-buffer-window buffer t)))
        (if window
            (quit-window t window)
          (kill-buffer buffer))))))

(defun emacsformacosx-notifier--open-download-page ()
  "Open the download page and close the notification."
  (browse-url emacsformacosx-notifier--download-url)
  (emacsformacosx-notifier--close))

(defun emacsformacosx-notifier--ignore (version)
  "Stop automatic notifications about VERSION and close the notification."
  (emacsformacosx-notifier--record :ignored version)
  (emacsformacosx-notifier--close)
  (message "Emacs %s will be ignored" version))

(defun emacsformacosx-notifier--notify (version)
  "Show that Emacs VERSION is available, without selecting the window."
  (let ((buffer (get-buffer-create emacsformacosx-notifier--buffer-name)))
    (with-current-buffer buffer
      (emacsformacosx-notifier-notice-mode)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "Emacs %s is available (you have %s).\n"
                        version emacs-version))
        (insert-text-button
         "[Open download page]"
         'follow-link t
         'help-echo emacsformacosx-notifier--download-url
         'action (lambda (_) (emacsformacosx-notifier--open-download-page)))
        (insert "  ")
        (insert-text-button
         "[Ignore this version]"
         'follow-link t
         'help-echo "Do not notify about this version again"
         'action (lambda (_) (emacsformacosx-notifier--ignore version)))
        (insert "  ")
        (insert-text-button
         "[Close]"
         'follow-link t
         'help-echo "Close this window"
         'action (lambda (_) (emacsformacosx-notifier--close))))
      (goto-char (point-min))
      (forward-line 1))
    (display-buffer buffer
                    '((display-buffer-reuse-window display-buffer-at-bottom)
                      (window-height . fit-window-to-buffer)))))

;;;; Checking

(defun emacsformacosx-notifier--handle-result (latest manual)
  "Report LATEST, the newest version or nil if the check failed.
If MANUAL is non-nil, always report something, even for an ignored version."
  (when latest
    (with-demoted-errors "emacsformacosx-notifier: %S"
      (emacsformacosx-notifier--record :last-success (float-time))))
  (cond
   ((null latest)
    (when manual
      (message "Could not check for a new Emacs version")))
   ((not (version< emacs-version latest))
    (when manual
      (message "Emacs %s is up to date" emacs-version)))
   ((or manual
        (not (equal latest (plist-get (emacsformacosx-notifier--read-state)
                                      :ignored))))
    (emacsformacosx-notifier--notify latest))))

;;;###autoload
(defun emacsformacosx-notifier-check ()
  "Check now whether a new Emacs version is available."
  (interactive)
  (message "Checking for a new Emacs version...")
  (emacsformacosx-notifier--fetch
   (lambda (latest)
     (emacsformacosx-notifier--handle-result latest t))))

(defun emacsformacosx-notifier--visible-p ()
  "Return non-nil if a notification could be seen.
A daemon without any client frame has nowhere to show it."
  (not (and (daemonp) (equal (terminal-name) "initial_terminal"))))

(defun emacsformacosx-notifier--maybe-check ()
  "Check quietly if an automatic check is due."
  (let ((now (float-time)))
    (when (and (emacsformacosx-notifier--visible-p)
               (emacsformacosx-notifier--due-p
                (emacsformacosx-notifier--read-state) now))
      ;; Record the attempt first.  If that fails, do not access the network,
      ;; as the check would then be repeated every hour.
      (when (condition-case err
                (progn
                  (emacsformacosx-notifier--record :last-attempt now)
                  t)
              (error
               (message "emacsformacosx-notifier: %s"
                        (error-message-string err))
               nil))
        (emacsformacosx-notifier--fetch
         (lambda (latest)
           (emacsformacosx-notifier--handle-result latest nil)))))))

;;;###autoload
(define-minor-mode emacsformacosx-notifier-mode
  "Automatically check for new Emacs versions on emacsformacosx.com.
Checks are made every `emacsformacosx-notifier-interval-days' days.
On systems other than macOS, this mode does nothing."
  :global t
  (when emacsformacosx-notifier--timer
    (cancel-timer emacsformacosx-notifier--timer)
    (setq emacsformacosx-notifier--timer nil))
  (when (and emacsformacosx-notifier-mode (eq system-type 'darwin))
    (setq emacsformacosx-notifier--timer
          (run-with-timer 30 3600 #'emacsformacosx-notifier--maybe-check))))

(provide 'emacsformacosx-notifier)
;;; emacsformacosx-notifier.el ends here
