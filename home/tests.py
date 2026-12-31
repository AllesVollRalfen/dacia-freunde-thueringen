from datetime import date

from django.urls import reverse

from home.models import (
    EventIndexPage,
    EventPage,
    GalleryPage,
    HomePage,
    NewsIndexPage,
    NewsPage,
    StandardPage,
    TeamPage,
)

from wagtail.models import Page, Site
from wagtail.test.utils import WagtailPageTestCase


class HomeSetUpTests(WagtailPageTestCase):
    """
    Tests for basic page structure setup and HomePage creation.
    """

    def test_root_create(self):
        root_page = Page.objects.get(pk=1)
        self.assertIsNotNone(root_page)

    def test_homepage_create(self):
        root_page = Page.objects.get(pk=1)
        homepage = HomePage(title="Home")
        root_page.add_child(instance=homepage)
        self.assertTrue(HomePage.objects.filter(title="Home").exists())


class HomeTests(WagtailPageTestCase):
    """
    Tests for homepage functionality and rendering.
    """

    def setUp(self):
        """
        Create a homepage instance for testing.
        """
        root_page = Page.get_first_root_node()
        Site.objects.create(hostname="testsite", root_page=root_page, is_default_site=True)
        self.homepage = HomePage(title="Home")
        root_page.add_child(instance=self.homepage)

    def test_homepage_is_renderable(self):
        self.assertPageIsRenderable(self.homepage)

    def test_homepage_template_used(self):
        response = self.client.get(self.homepage.url)
        self.assertTemplateUsed(response, "home/home_page.html")

    def test_homepage_release_metadata_and_mobile_menu(self):
        response = self.client.get(self.homepage.url)
        self.assertContains(response, '<html lang="de">')
        self.assertContains(response, '<meta name="description"')
        self.assertContains(response, 'rel="icon"')
        self.assertContains(response, "home/vendor/caveat/caveat.css")
        self.assertContains(response, "home/vendor/fontawesome/css/all.min.css")
        for host in ("fonts.googleapis.com", "fonts.gstatic.com", "cdnjs.cloudflare.com"):
            self.assertNotContains(response, host)
        self.assertContains(response, "home/js/mobile-menu.js")
        self.assertContains(response, "home/js/image-protection.js", count=1)
        self.assertNotContains(response, "{% static")

    def test_footer_links_to_wagtail_admin(self):
        response = self.client.get(self.homepage.url)
        admin_url = reverse("wagtailadmin_home")

        self.assertContains(response, f'href="{admin_url}"')
        self.assertContains(response, 'class="footer-admin-button"')
        self.assertContains(response, "Admin-Bereich")

    def test_public_page_templates_render(self):
        standard = StandardPage(title="Über uns", slug="ueber-uns")
        gallery = GalleryPage(title="Galerie", slug="galerie")
        team = TeamPage(title="Team", slug="team")
        news_index = NewsIndexPage(title="News", slug="news")
        event_index = EventIndexPage(title="Treffen", slug="treffen")

        for page in [standard, gallery, team, news_index, event_index]:
            self.homepage.add_child(instance=page)

        news = NewsPage(
            title="Testnachricht",
            slug="testnachricht",
            date=date(2026, 12, 4),
        )
        news_index.add_child(instance=news)

        event = EventPage(
            title="Testtreffen",
            slug="testtreffen",
            start_date=date(2027, 1, 1),
        )
        event_index.add_child(instance=event)

        for page in [standard, gallery, team, news_index, news, event_index, event]:
            with self.subTest(page=page.title):
                response = self.client.get(page.url)
                self.assertEqual(response.status_code, 200)
                self.assertContains(response, '<meta name="viewport"')
                self.assertContains(response, "home/js/mobile-menu.js")
                self.assertContains(response, "home/js/image-protection.js", count=1)
                self.assertNotContains(response, "{% static")

    def test_release_endpoints(self):
        robots = self.client.get(
            reverse("robots_txt"),
            secure=True,
            HTTP_HOST="testsite",
        )
        self.assertEqual(robots.status_code, 200)
        self.assertEqual(robots["Content-Type"], "text/plain; charset=utf-8")
        self.assertContains(robots, "Disallow: /admin/")
        self.assertContains(robots, "Sitemap: https://testsite/sitemap.xml")

        sitemap = self.client.get(
            reverse("wagtail_sitemap"),
            secure=True,
            HTTP_HOST="testsite",
        )
        self.assertEqual(sitemap.status_code, 200)
        self.assertContains(sitemap, "<urlset")

    def test_custom_404_page(self):
        response = self.client.get("/diese-seite-gibt-es-nicht/")
        self.assertEqual(response.status_code, 404)
        self.assertContains(response, "Seite nicht gefunden", status_code=404)

    def test_legal_pages_use_local_assets(self):
        for name in ("impressum", "datenschutz"):
            with self.subTest(page=name):
                response = self.client.get(reverse(name))
                self.assertEqual(response.status_code, 200)
                self.assertContains(response, "home/js/image-protection.js", count=1)
                self.assertContains(response, "home/vendor/caveat/caveat.css")
                self.assertContains(response, "home/vendor/fontawesome/css/all.min.css")
                for host in ("fonts.googleapis.com", "fonts.gstatic.com", "cdnjs.cloudflare.com"):
                    self.assertNotContains(response, host)

    def test_legacy_disclaimer_redirects_to_imprint(self):
        response = self.client.get(reverse("haftungsausschluss"))
        self.assertRedirects(response, reverse("impressum"), status_code=301)

    def test_footer_has_only_current_legal_links(self):
        response = self.client.get(reverse("impressum"))
        self.assertContains(response, f'href="{reverse("impressum")}"')
        self.assertContains(response, f'href="{reverse("datenschutz")}"')
        self.assertNotContains(response, f'href="{reverse("haftungsausschluss")}"')
        self.assertContains(response, "Externe Links")
        self.assertContains(response, "Technische Informationen")
