# Credits

- **Application images** (`ginflix-backend`, `ginflix-streamer`, `ginflix-frontend`,
  `ginflix-frontend-admin`): the application is course material, not covered by the licence of
  this repository. The repository does not contain it: the manifests pull the images from the
  Docker Hub account of the author of this repository (`zurban`), whose only change to them is v1.1
  of the admin page, which adds a fallback for `crypto.randomUUID`. The screenshots in
  `docs/images/` show the interface of the application.
- **ingress-nginx** and **metrics-server**, the Kubernetes Authors, Apache-2.0: see `third_party/`.
- Images pulled at run time, under their own licences: MongoDB (SSPL), Garage (AGPL-3.0), hey
  (Apache-2.0), curl, and Chromium with Selenium for the browser test.

Everything else is released under the MIT licence (`LICENSE`).
