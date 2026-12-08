# Copyright (c) 2023-present Plane Software, Inc. and contributors
# SPDX-License-Identifier: AGPL-3.0-only
# See the LICENSE file for details.

import pytest
from django.core.cache import cache
from rest_framework.throttling import AnonRateThrottle


@pytest.mark.contract
class TestInstanceInfoNotThrottled:
    """GET /api/instances/ runs on every page load and app users are anonymous there,
    so the per-IP anon budget must not apply (an office behind one IP got 429s)."""

    @pytest.fixture(autouse=True)
    def _clear_state(self):
        cache.delete_pattern("throttle_anon_*")
        yield
        cache.delete_pattern("throttle_anon_*")

    @pytest.mark.django_db
    def test_get_is_not_throttled(self, client):
        rate = AnonRateThrottle().get_rate()
        limit = int(rate.split("/")[0])
        codes = {client.get("/api/instances/").status_code for _ in range(limit + 5)}
        assert codes == {200}

    @pytest.mark.django_db
    def test_query_string_does_not_bypass_cache(self, client, settings):
        settings.DEBUG = False  # cache_response only stores outside DEBUG
        from plane.utils.cache import generate_cache_key

        for key in ("/api/instances/", "/api/instances/?x=1"):
            cache.delete(generate_cache_key(key, None))
        client.get("/api/instances/?x=1")
        assert cache.get(generate_cache_key("/api/instances/", None)) is not None
        assert cache.get(generate_cache_key("/api/instances/?x=1", None)) is None
