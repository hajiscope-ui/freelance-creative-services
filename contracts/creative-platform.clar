;; Freelance Creative Services Platform
;; Manages portfolio, projects, and client interactions for creative professionals

;; Define constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-insufficient-payment (err u105))

;; Define data variables
(define-data-var next-freelancer-id uint u1)
(define-data-var next-project-id uint u1)
(define-data-var platform-fee-percent uint u5)

;; Define data structures
(define-map freelancers
  { freelancer-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    specialty: (string-ascii 50),
    portfolio-url: (string-ascii 200),
    hourly-rate: uint,
    active: bool,
    rating: uint,
    completed-projects: uint
  }
)

(define-map projects
  { project-id: uint }
  {
    client: principal,
    freelancer-id: uint,
    title: (string-ascii 100),
    description: (string-ascii 500),
    budget: uint,
    deadline: uint,
    status: (string-ascii 20),
    created-at: uint,
    payment-released: bool
  }
)

(define-map project-applications
  { project-id: uint, freelancer-id: uint }
  {
    proposal: (string-ascii 300),
    quoted-price: uint,
    estimated-time: uint,
    applied-at: uint
  }
)

(define-map client-freelancer-ratings
  { client: principal, freelancer-id: uint, project-id: uint }
  {
    rating: uint,
    feedback: (string-ascii 300)
  }
)

;; Register as freelancer
(define-public (register-freelancer (name (string-ascii 100)) (specialty (string-ascii 50)) (portfolio-url (string-ascii 200)) (hourly-rate uint))
  (let ((freelancer-id (var-get next-freelancer-id)))
    (map-set freelancers
      { freelancer-id: freelancer-id }
      {
        owner: tx-sender,
        name: name,
        specialty: specialty,
        portfolio-url: portfolio-url,
        hourly-rate: hourly-rate,
        active: true,
        rating: u0,
        completed-projects: u0
      }
    )
    (var-set next-freelancer-id (+ freelancer-id u1))
    (ok freelancer-id)
  )
)

;; Create project posting
(define-public (create-project (title (string-ascii 100)) (description (string-ascii 500)) (budget uint) (deadline uint))
  (let ((project-id (var-get next-project-id)))
    (map-set projects
      { project-id: project-id }
      {
        client: tx-sender,
        freelancer-id: u0,
        title: title,
        description: description,
        budget: budget,
        deadline: deadline,
        status: "open",
        created-at: stacks-block-height,
        payment-released: false
      }
    )
    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

;; Apply for project
(define-public (apply-for-project (project-id uint) (freelancer-id uint) (proposal (string-ascii 300)) (quoted-price uint) (estimated-time uint))
  (let ((project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (freelancer (unwrap! (map-get? freelancers { freelancer-id: freelancer-id }) err-not-found)))
    (asserts! (is-eq (get owner freelancer) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status project) "open") err-invalid-status)
    (map-set project-applications
      { project-id: project-id, freelancer-id: freelancer-id }
      {
        proposal: proposal,
        quoted-price: quoted-price,
        estimated-time: estimated-time,
        applied-at: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Assign project to freelancer
(define-public (assign-project (project-id uint) (freelancer-id uint))
  (let ((project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (application (unwrap! (map-get? project-applications { project-id: project-id, freelancer-id: freelancer-id }) err-not-found)))
    (asserts! (is-eq (get client project) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status project) "open") err-invalid-status)
    (map-set projects
      { project-id: project-id }
      (merge project {
        freelancer-id: freelancer-id,
        status: "assigned",
        budget: (get quoted-price application)
      })
    )
    (ok true)
  )
)

;; Complete project
(define-public (complete-project (project-id uint))
  (let ((project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (freelancer (unwrap! (map-get? freelancers { freelancer-id: (get freelancer-id project) }) err-not-found)))
    (asserts! (is-eq (get owner freelancer) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status project) "assigned") err-invalid-status)
    (map-set projects
      { project-id: project-id }
      (merge project { status: "completed" })
    )
    (ok true)
  )
)

;; Release payment
(define-public (release-payment (project-id uint))
  (let ((project (unwrap! (map-get? projects { project-id: project-id }) err-not-found))
        (freelancer (unwrap! (map-get? freelancers { freelancer-id: (get freelancer-id project) }) err-not-found)))
    (asserts! (is-eq (get client project) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status project) "completed") err-invalid-status)
    (asserts! (not (get payment-released project)) err-invalid-status)
    (map-set projects
      { project-id: project-id }
      (merge project { payment-released: true })
    )
    (map-set freelancers
      { freelancer-id: (get freelancer-id project) }
      (merge freelancer { completed-projects: (+ (get completed-projects freelancer) u1) })
    )
    (ok true)
  )
)

;; Rate freelancer
(define-public (rate-freelancer (project-id uint) (freelancer-id uint) (rating uint) (feedback (string-ascii 300)))
  (let ((project (unwrap! (map-get? projects { project-id: project-id }) err-not-found)))
    (asserts! (is-eq (get client project) tx-sender) err-unauthorized)
    (asserts! (get payment-released project) err-invalid-status)
    (asserts! (<= rating u5) err-invalid-status)
    (map-set client-freelancer-ratings
      { client: tx-sender, freelancer-id: freelancer-id, project-id: project-id }
      {
        rating: rating,
        feedback: feedback
      }
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-freelancer (freelancer-id uint))
  (map-get? freelancers { freelancer-id: freelancer-id })
)

(define-read-only (get-project (project-id uint))
  (map-get? projects { project-id: project-id })
)

(define-read-only (get-application (project-id uint) (freelancer-id uint))
  (map-get? project-applications { project-id: project-id, freelancer-id: freelancer-id })
)

(define-read-only (get-rating (client principal) (freelancer-id uint) (project-id uint))
  (map-get? client-freelancer-ratings { client: client, freelancer-id: freelancer-id, project-id: project-id })
)

(define-read-only (get-total-freelancers)
  (- (var-get next-freelancer-id) u1)
)

(define-read-only (get-total-projects)
  (- (var-get next-project-id) u1)
)

(define-read-only (get-platform-fee)
  (var-get platform-fee-percent)
)


;; title: creative-platform
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

