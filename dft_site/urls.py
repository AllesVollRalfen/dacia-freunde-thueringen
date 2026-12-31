from django.conf import settings
from django.urls import include, path, re_path
from django.contrib import admin
from django.views.generic import TemplateView
from django.views.generic import RedirectView

from wagtail.admin import urls as wagtailadmin_urls
from wagtail import urls as wagtail_urls
from wagtail.documents import urls as wagtaildocs_urls
from wagtail.contrib.sitemaps.views import sitemap

from search import views as search_views
from dft_site.views import favicon, robots_txt

urlpatterns = [
    path("favicon.ico", favicon, name="favicon"),
    path("robots.txt", robots_txt, name="robots_txt"),
    path("sitemap.xml", sitemap, name="wagtail_sitemap"),
    path("django-admin/", admin.site.urls),
    path("admin/", include(wagtailadmin_urls)),
    path("impressum/", TemplateView.as_view(template_name="home/impressum.html"), name="impressum"),
    path("datenschutz/", TemplateView.as_view(template_name="home/datenschutz.html"), name="datenschutz"),
    path("haftungsausschluss/", RedirectView.as_view(pattern_name="impressum", permanent=True), name="haftungsausschluss"),
    path("documents/", include(wagtaildocs_urls)),
    path("search/", search_views.search, name="search"),
]


if settings.DEBUG:
    from django.conf.urls.static import static
    from django.contrib.staticfiles.urls import staticfiles_urlpatterns

    from django.http import HttpResponseNotFound

    # Mirror the private media paths in deploy/nginx-dft.conf before static().
    urlpatterns += [
        re_path(
            r"^media/(?:original_images/|wagtail_uploads/|images/[^/]+\.original(?:_[^./]+)?\.[^./]+$)",
            lambda request: HttpResponseNotFound(),
        ),
    ]

    # Serve static and media files from development server
    urlpatterns += staticfiles_urlpatterns()
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)

urlpatterns = urlpatterns + [
    # For anything not caught by a more specific rule above, hand over to
    # Wagtail's page serving mechanism. This should be the last pattern in
    # the list:
    path("", include(wagtail_urls)),
    # Alternatively, if you want Wagtail pages to be served from a subpath
    # of your site, rather than the site root:
    #    path("pages/", include(wagtail_urls)),
]
