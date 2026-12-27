;;; emacsformacosx-notifier-test.el --- Tests  -*- lexical-binding: t; -*-

;; SPDX-License-Identifier: MIT

;;; Commentary:

;; These tests never access the network.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'emacsformacosx-notifier)

(defconst efmn-test-feed
  "HTTP/1.1 200 OK\n\n<feed>
<id>tag:emacsformacosx.com,2010:emacs-builds/Emacs-30.2-2-universal.dmg</id>
<id>tag:emacsformacosx.com,2010:emacs-builds/Emacs-31.1-1-universal.dmg</id>
<id>tag:emacsformacosx.com,2010:emacs-builds/Emacs-31.1-universal.dmg</id>
<id>tag:emacsformacosx.com,2010:emacs-builds/Emacs-9.9-universal.dmg</id>
</feed>")

(defmacro efmn-test-with (&rest body)
  "Run BODY with a temporary state file, fake Emacs 30.2 and captured output.
Within BODY, `messages' and `notified' hold what was reported."
  (declare (indent 0) (debug t))
  `(let* ((dir (make-temp-file "efmn" t))
          (emacsformacosx-notifier-state-file (expand-file-name "s/state.eld" dir))
          (emacs-version "30.2")
          (messages nil)
          (notified nil))
     (ignore messages notified)
     (unwind-protect
         (cl-letf (((symbol-function 'message)
                    (lambda (f &rest args)
                      (when f (push (apply #'format f args) messages))))
                   ((symbol-function 'emacsformacosx-notifier--notify)
                    (lambda (v) (push v notified))))
           ,@body)
       (delete-directory dir t))))

(defun efmn-test-responder (status body)
  "Return a fake `url-retrieve' answering with STATUS and BODY."
  (lambda (_url callback &rest _)
    (with-current-buffer (generate-new-buffer " *efmn-test*")
      (insert body)
      (funcall callback status)
      nil)))

(ert-deftest efmn-latest-version ()
  (with-temp-buffer
    (insert efmn-test-feed)
    (should (equal (emacsformacosx-notifier--latest-in-buffer) "31.1")))
  (with-temp-buffer
    (insert "<html>Not a feed</html>")
    (should-not (emacsformacosx-notifier--latest-in-buffer))))

(ert-deftest efmn-due ()
  (let ((emacsformacosx-notifier-interval-days 7)
        (now 10000000.0)
        (day 86400))
    (cl-flet ((due (success attempt)
                (emacsformacosx-notifier--due-p
                 (list :last-success (and success (- now (* success day)))
                       :last-attempt (and attempt (- now (* attempt day))))
                 now)))
      (should (emacsformacosx-notifier--due-p nil now))
      (should-not (due 6.9 6.9))
      (should (due 7 7))
      ;; Failed: wait one day, then retry.
      (should-not (due 7.5 0.5))
      (should (due 8 1))
      (should-not (due nil 0.5))
      ;; The clock was set back.
      (should (due -1 -1)))))

(ert-deftest efmn-state-round-trip ()
  (efmn-test-with
    (should-not (emacsformacosx-notifier--read-state))
    (emacsformacosx-notifier--record :last-attempt 1.5)
    (emacsformacosx-notifier--record :ignored "31.1")
    (should (equal (emacsformacosx-notifier--read-state)
                   '(:last-attempt 1.5 :ignored "31.1")))))

(ert-deftest efmn-broken-state ()
  (efmn-test-with
    (make-directory (file-name-directory emacsformacosx-notifier-state-file) t)
    (dolist (text '("" "(:a" "foo" "(:a . 1)" "(:a)" "\"x\""))
      (write-region text nil emacsformacosx-notifier-state-file nil 'quiet)
      (should-not (emacsformacosx-notifier--read-state)))
    (emacsformacosx-notifier--record :ignored "31.1")
    (should (equal (emacsformacosx-notifier--read-state) '(:ignored "31.1")))))

(ert-deftest efmn-handle-new-version ()
  (efmn-test-with
    (emacsformacosx-notifier--handle-result "31.1" nil)
    (should (equal notified '("31.1")))
    (should (plist-get (emacsformacosx-notifier--read-state) :last-success))))

(ert-deftest efmn-handle-ignored-version ()
  (efmn-test-with
    (emacsformacosx-notifier--ignore "31.1")
    (emacsformacosx-notifier--handle-result "31.1" nil)
    (should-not notified)
    (emacsformacosx-notifier--handle-result "31.1" t)
    (should (equal notified '("31.1")))
    (emacsformacosx-notifier--handle-result "31.2" nil)
    (should (equal notified '("31.2" "31.1")))))

(ert-deftest efmn-handle-up-to-date ()
  (efmn-test-with
    (emacsformacosx-notifier--handle-result "30.2" nil)
    (should-not messages)
    (emacsformacosx-notifier--handle-result "30.2" t)
    (should (equal messages '("Emacs 30.2 is up to date")))
    (should-not notified)))

(ert-deftest efmn-failure ()
  (efmn-test-with
    (dolist (fake (list (efmn-test-responder '(:error (error http 500))
                                             efmn-test-feed)
                        (efmn-test-responder nil "garbage")
                        (lambda (&rest _) (error "No network"))))
      (cl-letf (((symbol-function 'url-retrieve) fake))
        (delete-file emacsformacosx-notifier-state-file)
        (setq messages nil)
        (emacsformacosx-notifier--maybe-check)
        (should-not messages)
        (should (plist-get (emacsformacosx-notifier--read-state) :last-attempt))
        (should-not (plist-get (emacsformacosx-notifier--read-state)
                               :last-success))
        (emacsformacosx-notifier-check)
        (should (equal (car messages)
                       "Could not check for a new Emacs version"))))
    (should-not notified)))

(ert-deftest efmn-timeout ()
  (efmn-test-with
    (let ((emacsformacosx-notifier--timeout 0.05)
          (buffer (generate-new-buffer " *efmn-hang*"))
          (results nil))
      (cl-letf (((symbol-function 'url-retrieve) (lambda (&rest _) buffer)))
        (emacsformacosx-notifier--fetch (lambda (v) (push v results)))
        (should-not results)
        (sleep-for 0.3)
        (should (equal results '(nil)))
        (should-not (buffer-live-p buffer))))))

(ert-deftest efmn-automatic-check-once ()
  (efmn-test-with
    (let* ((calls 0)
           (fake (efmn-test-responder nil efmn-test-feed)))
      (cl-letf (((symbol-function 'url-retrieve)
                 (lambda (&rest args)
                   (setq calls (1+ calls))
                   (apply fake args))))
        (emacsformacosx-notifier--maybe-check)
        (emacsformacosx-notifier--maybe-check)
        (should (= calls 1))
        (should (equal notified '("31.1")))))))

(ert-deftest efmn-no-network-if-state-unwritable ()
  (efmn-test-with
    (let ((calls 0))
      (cl-letf (((symbol-function 'emacsformacosx-notifier--record)
                 (lambda (&rest _) (error "Read-only")))
                ((symbol-function 'url-retrieve)
                 (lambda (&rest _) (setq calls (1+ calls)))))
        (emacsformacosx-notifier--maybe-check)
        (should (= calls 0))))))

(ert-deftest efmn-notification-buffer ()
  (let ((selected (selected-window))
        (opened nil))
    (cl-letf (((symbol-function 'browse-url) (lambda (url &rest _) (push url opened))))
      (emacsformacosx-notifier--notify "99.1")
      (should (eq (selected-window) selected))
      (with-current-buffer "*emacsformacosx-notifier*"
        (should (string-search "Emacs 99.1 is available" (buffer-string)))
        (goto-char (point-min))
        (search-forward "[Open")
        (push-button (1- (point))))
      (should (equal opened '("https://emacsformacosx.com/")))
      (should-not (get-buffer "*emacsformacosx-notifier*")))))

(ert-deftest efmn-close-and-ignore-buttons ()
  (let* ((dir (make-temp-file "efmn" t))
         (emacsformacosx-notifier-state-file (expand-file-name "state.eld" dir)))
    (unwind-protect
        (dolist (case '(("[Close" . nil) ("[Ignore" . "99.1")))
          (emacsformacosx-notifier--notify "99.1")
          (should (= (length (window-list)) 2))
          (with-current-buffer "*emacsformacosx-notifier*"
            (goto-char (point-min))
            (search-forward (car case))
            (push-button (1- (point))))
          (should-not (get-buffer "*emacsformacosx-notifier*"))
          (should (= (length (window-list)) 1))
          (should (equal (plist-get (emacsformacosx-notifier--read-state)
                                    :ignored)
                         (cdr case))))
      (delete-directory dir t))))

(ert-deftest efmn-mode-timer ()
  (let ((system-type 'darwin))
    (emacsformacosx-notifier-mode 1)
    (should (timerp emacsformacosx-notifier--timer))
    (emacsformacosx-notifier-mode -1)
    (should-not emacsformacosx-notifier--timer))
  (let ((system-type 'gnu/linux))
    (emacsformacosx-notifier-mode 1)
    (should-not emacsformacosx-notifier--timer)
    (emacsformacosx-notifier-mode -1)))

(provide 'emacsformacosx-notifier-test)
;;; emacsformacosx-notifier-test.el ends here
